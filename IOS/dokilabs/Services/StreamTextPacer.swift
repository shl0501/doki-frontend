import Foundation

/// 서버가 덩어리로 주는 대사를 화면에서 **단어 단위로** 풀어 준다.
///
/// chat-svc 는 Gemini 가 주는 청크를 그대로 흘려보내고, 그 청크는 45자쯤 된다(실측
/// 24개 델타 중 대부분이 39~56자). 받는 즉시 그리면 45자가 한 번에 튀어나온다.
///
/// 그렇다고 글자 하나씩 그리면 어절 중간에서 끊겨 읽기가 불편하다 — "안녕하" 까지만
/// 보이는 순간이 계속 생긴다. 그래서 **어절(공백으로 나뉜 덩어리) 단위로** 드러낸다.
/// 한국어는 어절이 3~4자라 이 단위가 눈이 따라가기에 자연스럽다.
///
/// 속도는 글자 수로 잰다. 어절마다 길이가 달라서 "초당 몇 어절"로 잡으면 긴 어절이
/// 나올 때 확 빨라 보인다.
@MainActor
final class StreamTextPacer {

    /// 새로 드러난 글자. 호출부는 이걸 받아 말풍선을 그린다.
    private let onReveal: (String) -> Void

    /// 기본 속도(초당 글자).
    ///
    /// 읽으면서 따라갈 수 있는 속도로 잡는다. 한국어 묵독은 초당 12~18자쯤이고,
    /// 그보다 빠르면 "떠 있는 걸 나중에 읽는" 느낌이 된다. 28자로 뒀더니 따라잡기까지
    /// 붙어 실효 40자/초가 나왔고, 눈이 못 따라간다는 지적을 받았다.
    private let baseRate: Double

    /// 이만큼 밀리면 속도를 올린다.
    ///
    /// 문턱을 높게 잡는다. 낮으면 조금만 쌓여도 가속이 걸려 기본 속도가 무의미해진다 —
    /// 실제로 40자 문턱에서는 대부분의 턴이 계속 가속 상태였다.
    private let catchUpThreshold: Int

    /// 공백 없이 이만큼 쌓이면 어절이 안 끝나도 내보낸다. 긴 URL 이나 공백 없는
    /// 문장에서 화면이 멈춰 보이는 걸 막는다.
    private let maxHeldTail = 24

    /// 노출 시각(초). 진단용 — flush 때 한 번에 보고한다.
    private var revealTimes: [Double] = []
    private let startedAt = Date()

    private var buffer = ""
    /// 서버가 더 보낼 게 없다. 마지막 어절을 붙잡아 둘 이유가 사라진다.
    private var inputFinished = false
    private var task: Task<Void, Never>?

    init(
        baseRate: Double = 11,
        catchUpThreshold: Int = 120,
        onReveal: @escaping (String) -> Void
    ) {
        self.baseRate = baseRate
        self.catchUpThreshold = catchUpThreshold
        self.onReveal = onReveal
    }

    /// 서버에서 받은 조각을 넣는다. 표시는 이 호출과 무관하게 제 속도로 진행된다.
    func append(_ text: String) {
        guard !text.isEmpty else { return }
        buffer += text
        inputFinished = false
        start()
    }

    /// 서버 전송이 끝났다고 알린다. **남은 걸 쏟아내지 않는다** —
    /// 서버는 2.8초에 끝나는데 표시는 15초짜리라, 여기서 비우면 나머지가 통째로 튄다.
    /// 마지막 어절까지 붙잡아 두던 규칙만 풀어 준다.
    func finishInput() {
        inputFinished = true
    }

    /// 버퍼가 다 흘러나갈 때까지 기다린다. 호출부는 이걸 기다린 뒤 정본으로 맞춘다.
    func drain() async {
        while !buffer.isEmpty || task != nil {
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        report()
    }

    /// 이번 턴의 노출 리듬을 한 줄로 남긴다. audio-bridge `/trace` 로 간다.
    private func report() {
        guard revealTimes.count > 1 else { return }
        let gaps = zip(revealTimes.dropFirst(), revealTimes).map { $0 - $1 }
        let median = gaps.sorted()[gaps.count / 2]
        let stalls = gaps.filter { $0 > 0.5 }.count
        AppTrace.send(String(
            format: "🖊 노출 %d회 %.1f초 중앙간격 %.2fs 멈춤 %d",
            revealTimes.count, revealTimes.last ?? 0, median, stalls
        ))
        revealTimes.removeAll()
    }

    /// 버린다. 초안이 무효가 됐을 때(`draft_reset`) 부른다.
    func reset() {
        task?.cancel()
        task = nil
        buffer = ""
        inputFinished = false
    }

    private func start() {
        guard task == nil else { return }
        task = Task { [weak self] in
            while let self, !Task.isCancelled {
                guard let word = self.takeWord() else {
                    // 아직 어절이 안 끝났다. 다음 조각을 기다린다.
                    if self.buffer.isEmpty { break }
                    try? await Task.sleep(nanoseconds: 30_000_000)
                    continue
                }
                self.revealTimes.append(Date().timeIntervalSince(self.startedAt))
                self.onReveal(word)
                // **어절 길이에 비례해 쉰다.** 예산을 적립하는 방식은 남은 예산에 따라
                // 간격이 0.04~0.44초로 들쭉날쭉해서, 같은 평균 속도라도 훅 빨라지는
                // 순간이 생긴다. 길이로 직접 계산하면 리듬이 고르다.
                let seconds = Double(word.count) / self.currentRate()
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            }
            self?.task = nil
        }
    }

    /// 지금 속도(초당 글자). 너무 밀리면 조금 빨라진다 — 2배까지만.
    ///
    /// 자막이 소리보다 늦어도 된다고 정했지만, 한없이 늦으면 다음 턴이 시작된 뒤에도
    /// 지난 대사가 흐른다. 그 선만 막는 장치라 평소에는 걸리지 않아야 한다.
    private func currentRate() -> Double {
        let backlog = buffer.count
        guard backlog > catchUpThreshold else { return baseRate }
        return baseRate * min(2.0, Double(backlog) / Double(catchUpThreshold))
    }

    /// 확정된 어절 하나를 꺼낸다. 아직 안 끝났으면 nil.
    ///
    /// 마지막 어절은 남겨 둔다 — 뒤에 글자가 더 붙을 수 있어서, 지금 내보내면
    /// 그 어절이 두 번에 나뉘어 그려진다. 공백이 한참 안 오면 그때는 내보낸다.
    private func takeWord() -> String? {
        guard !buffer.isEmpty else { return nil }

        let settled: String.Index
        if let lastSpace = buffer.lastIndex(where: { $0.isWhitespace }) {
            settled = buffer.index(after: lastSpace)
        } else if inputFinished || buffer.count >= maxHeldTail {
            // 더 올 게 없거나(전송 완료), 공백이 한참 안 온다. 붙잡아 둘 이유가 없다.
            settled = buffer.endIndex
        } else {
            return nil
        }

        guard let next = wordEnd(from: buffer.startIndex, limit: settled) else { return nil }
        let word = String(buffer[buffer.startIndex..<next])
        buffer.removeSubrange(buffer.startIndex..<next)
        return word
    }

    /// `from` 에서 시작하는 어절의 끝(뒤따르는 공백 포함).
    private func wordEnd(from start: String.Index, limit: String.Index) -> String.Index? {
        guard start < limit else { return nil }
        var index = start
        while index < limit, !buffer[index].isWhitespace {
            index = buffer.index(after: index)
        }
        while index < limit, buffer[index].isWhitespace {
            index = buffer.index(after: index)
        }
        return index > start ? index : nil
    }
}

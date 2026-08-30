import Foundation

/// 서버가 덩어리로 주는 대사를 화면에서 **한 글자씩** 풀어 준다.
///
/// chat-svc 는 Gemini 가 주는 청크를 그대로 흘려보내고, 그 청크는 45자쯤 된다(실측
/// 24개 델타 중 대부분이 39~56자). 받는 즉시 그리면 45자가 한 번에 튀어나온다.
///
/// 예전에는 어절(공백으로 나뉜 덩어리) 단위로 냈다. 어절 중간에서 끊기는 게
/// 어색하다고 봤기 때문인데, 실제로는 두 가지가 나빴다.
///
/// - **첫 글자가 늦다.** 어절은 공백이 와야 확정되므로, 말이 시작되는 순간을
///   3~4자만큼 미룬다. 서버 응답이 이미 2.4초 걸리는데 거기에 더 붙었다.
/// - **간격이 튄다.** 어절 길이가 1자에서 7자까지 제각각이라, 같은 평균 속도라도
///   긴 어절이 나올 때 화면이 멈췄다가 훅 움직이는 것처럼 보였다.
///
/// 한 글자씩 내면 둘 다 사라진다. 첫 글자가 도착 즉시 나가고, 간격이 늘 일정하다.
/// 어절 중간에서 끊기는 건 타자를 치는 모습 그 자체라 오히려 자연스럽다.
/// 대신 **문장 끝에서만** 한 박자 쉬어 숨 고르는 자리를 만든다.
@MainActor
final class StreamTextPacer {

    /// 새로 드러난 글자 하나. 호출부는 이걸 받아 말풍선에 이어붙인다.
    private let onReveal: (String) -> Void

    /// 기본 속도(초당 글자).
    ///
    /// 어절 단위로 낼 때는 11자였다. 그때는 한 번에 2~3자가 함께 튀어나와서, 같은
    /// 초당 11자라도 **화면이 움직이는 순간**은 초당 4번쯤이었다. 글자 단위로 바꾸니
    /// 같은 값이 "한 글자씩 또박또박"이 되어 눈에 띄게 느려졌다.
    ///
    /// 그래서 글자 단위에 맞춰 다시 잡는다. 한국어 묵독은 초당 12~18자인데, 읽는
    /// 속도보다 조금 빠른 편이 "쓰는 걸 지켜본다"가 아니라 "말이 흐른다"로 읽힌다.
    private let baseRate: Double

    /// 이만큼 밀리면 속도를 올린다.
    ///
    /// 문턱을 높게 잡는다. 낮으면 조금만 쌓여도 가속이 걸려 기본 속도가 무의미해진다 —
    /// 실제로 40자 문턱에서는 대부분의 턴이 계속 가속 상태였다.
    private let catchUpThreshold: Int

    /// 이번 턴에 쓸 속도(초당 글자). **턴이 시작될 때 한 번 정하고 끝까지 안 바꾼다.**
    ///
    /// 매 글자마다 남은 버퍼를 보고 다시 계산하면, 글자가 줄어드는 동안 속도가 계속
    /// 변해 한 문장 안에서도 빨라졌다 느려진다. 사람이 타자 치는 리듬은 그렇지 않다.
    private var lockedRate: Double?

    /// 노출 시각(초). 진단용 — flush 때 한 번에 보고한다.
    private var revealTimes: [Double] = []
    private let startedAt = Date()

    private var buffer = ""
    /// 청크가 문장부호에서 끝났을 때 다음 글자를 보고 경계를 확정하기 위한 상태.
    private var pendingSentenceBoundary = false
    /// 서버가 더 보낼 게 없다. 남은 글자만 흘려보내면 이 턴이 끝난다.
    private var inputFinished = false
    private var task: Task<Void, Never>?

    init(
        baseRate: Double = 22,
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
        lockedRate = nil
        pendingSentenceBoundary = false
    }

    private func start() {
        guard task == nil else { return }
        task = Task { [weak self] in
            // **첫 글자는 즉시 내보낸다.** 여기서 쉬고 시작하면 말이 시작되는 순간이
            // 통째로 늦어진다 — 서버 응답이 이미 2.4초 걸리는데 거기에 더 붙는다.
            //
            // 다음 글자를 낼 **시각**을 기준으로 돈다. `sleep(간격)` 을 반복하면 매번
            // 늦은 만큼이 쌓여(스케줄러는 요청보다 늘 조금 더 잔다) 뒤로 갈수록
            // 느려진다. 목표 시각에서 지금을 빼면 그 오차가 다음 번에 상쇄된다.
            var due = Date()
            while let self, !Task.isCancelled {
                if self.pendingSentenceBoundary, let next = self.buffer.first {
                    self.pendingSentenceBoundary = false
                    let pause = DialoguePacing.confirmedPause(before: next)
                    if pause > 0 {
                        try? await Task.sleep(nanoseconds: UInt64(pause * 1_000_000_000))
                        guard !Task.isCancelled else { break }
                        due = Date()
                    }
                }
                guard let letter = self.takeCharacter() else { break }
                self.revealTimes.append(Date().timeIntervalSince(self.startedAt))
                self.onReveal(String(letter))
                // 한 글자마다 같은 간격으로 쉰다. 어절 단위로 묶으면 긴 어절이 나올 때
                // 확 튀는데, 글자 단위는 간격이 늘 일정해서 리듬이 고르다.
                // 문장 끝에서는 다음 문장으로 넘어가기 전에 한 박자 더 쉰다.
                let seconds = DialoguePacing.revealInterval(
                    after: letter,
                    next: self.buffer.first,
                    inputFinished: self.inputFinished,
                    charactersPerSecond: self.currentRate()
                )
                self.pendingSentenceBoundary = DialoguePacing.awaitsBoundaryConfirmation(
                    after: letter,
                    next: self.buffer.first,
                    inputFinished: self.inputFinished
                )
                due = due.addingTimeInterval(seconds)
                let wait = due.timeIntervalSinceNow
                // 이미 지났으면(앱이 잠깐 바빴다) 쉬지 않고 바로 다음 글자로 간다.
                if wait > 0 {
                    try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                } else {
                    // 너무 많이 밀렸으면 기준을 지금으로 당긴다. 안 그러면 밀린 만큼
                    // 글자가 한꺼번에 쏟아진다.
                    if wait < -0.5 { due = Date() }
                }
            }
            self?.task = nil
        }
    }

    /// 이번 턴의 속도(초당 글자). **한 번 정하면 턴이 끝날 때까지 그대로다.**
    ///
    /// 예전에는 남은 버퍼를 매 글자마다 다시 봤다. 그러면 글자가 줄어드는 동안 속도가
    /// 계속 변해서, 같은 문장 안에서도 앞은 빠르고 뒤는 느려진다. "주르르륵 일정하게"
    /// 흐르는 느낌이 여기서 깨졌다.
    ///
    /// **서버 전송이 끝난 뒤에** 정한다. 첫 델타는 2자짜리라, 그때 재면 아무리 긴
    /// 대사여도 늘 기본 속도로 잠긴다 — 뒤이어 40자가 몰려와도 반영되지 않는다.
    /// 전송이 끝나면 전체 길이를 알 수 있으니 그때 한 번만 판단한다.
    private func currentRate() -> Double {
        if let lockedRate { return lockedRate }
        let backlog = buffer.count
        let rate = backlog > catchUpThreshold
            ? baseRate * min(2.0, Double(backlog) / Double(catchUpThreshold))
            : baseRate
        // 아직 더 올 게 있으면 잠그지 않는다. 길이를 다 모르는 상태다.
        if inputFinished { lockedRate = rate }
        return rate
    }

    /// 글자 하나를 꺼낸다. 비었으면 nil.
    ///
    /// **붙잡아 두지 않는다.** 어절 단위로 낼 때는 마지막 어절을 남겨야 했다 — 뒤에
    /// 글자가 더 붙으면 그 어절이 두 번에 나뉘어 그려지니까. 글자는 한 번 나가면
    /// 뒤에 뭐가 오든 그 글자 자체는 변하지 않아서 기다릴 이유가 없다.
    ///
    /// 그 덕에 첫 글자가 도착 즉시 나간다. 어절 단위였을 때는 공백이 올 때까지
    /// 기다리느라 말이 시작되는 순간이 통째로 늦어졌다.
    private func takeCharacter() -> Swift.Character? {
        guard !buffer.isEmpty else { return nil }
        return buffer.removeFirst()
    }
}

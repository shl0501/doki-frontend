import Foundation

/// 스트리밍 대사를 문장 단위 말풍선으로 나누는 완충기.
///
/// 마침표만 보고 즉시 자르면 소수점과 `?!` 같은 연속 부호를 잘못 나눈다. 문장
/// 부호가 끝난 뒤 공백이나 줄바꿈이 확인됐을 때만 앞 문장을 확정하고, 응답 종료 시
/// 남은 꼬리를 마지막 문장으로 내보낸다.
struct DialogueSentenceBuffer {
    private static let enders: Set<Swift.Character> = [".", "!", "?", "…", "~"]

    private(set) var current = ""
    /// 마지막 비공백 글자가 문장 종결 부호였는지 기억한다. 새 글자를 받을 때마다
    /// 전체 문자열을 다시 훑지 않아, 긴 스트림도 입력 길이에 비례해 처리된다.
    private var waitingForBoundaryWhitespace = false

    mutating func append(_ text: String) -> [String] {
        guard !text.isEmpty else { return [] }
        var sentences: [String] = []

        for character in text {
            if character.isWhitespace, waitingForBoundaryWhitespace {
                let sentence = current.trimmingCharacters(in: .whitespacesAndNewlines)
                if !sentence.isEmpty { sentences.append(sentence) }
                current = ""
                waitingForBoundaryWhitespace = false
                continue
            }

            // 문장 사이의 여러 공백은 새 말풍선 앞에 남기지 않는다.
            if character.isWhitespace, current.isEmpty { continue }

            current.append(character)
            if Self.enders.contains(character) {
                waitingForBoundaryWhitespace = true
            } else if !character.isWhitespace {
                // `3.14`처럼 종결 부호 뒤에 바로 글자가 오면 문장 경계가 아니다.
                waitingForBoundaryWhitespace = false
            }
        }

        return sentences
    }

    mutating func finish() -> [String] {
        let tail = current.trimmingCharacters(in: .whitespacesAndNewlines)
        reset()
        return tail.isEmpty ? [] : [tail]
    }

    mutating func reset() {
        current = ""
        waitingForBoundaryWhitespace = false
    }

    static func sentences(in text: String) -> [String] {
        var buffer = DialogueSentenceBuffer()
        var sentences = buffer.append(text)
        sentences.append(contentsOf: buffer.finish())
        return sentences
    }

    /// 서버 세그먼트가 문장 경계와 일치한다고 가정하지 않고, 한 대사로 합친 뒤
    /// 화면 말풍선 기준으로 다시 나눈다.
    static func sentences(in segments: [String]) -> [String] {
        let whole = segments
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return sentences(in: whole)
    }

}

/// 오프닝처럼 사용자 입력과 경합할 수 있는 비동기 작업의 세대를 구분한다.
struct DialogueGeneration {
    private(set) var token = 0

    mutating func invalidate() {
        token &+= 1
    }

    func accepts(_ candidate: Int) -> Bool {
        candidate == token
    }
}

/// 통화 화면에서 펼쳐 볼 수 있는 **현재 대화 턴**의 메시지 ID를 순서대로 보관한다.
/// 사용자 발화 하나와 이어지는 캐릭터 문장들을 묶고, 지난 턴은 섞지 않는다.
struct DialogueTurnHistory {
    private(set) var messageIDs: [Int] = []

    mutating func beginTurn() {
        messageIDs.removeAll()
    }

    mutating func record(messageID: Int, fromMe _: Bool) {
        guard !messageIDs.contains(messageID) else { return }
        messageIDs.append(messageID)
    }

    mutating func remove(messageIDs removedIDs: [Int]) {
        guard !removedIDs.isEmpty else { return }
        let removed = Set(removedIDs)
        messageIDs.removeAll { removed.contains($0) }
    }
}

/// 글자 노출 간격을 한곳에서 정해 스트리밍과 테스트가 같은 규칙을 쓴다.
enum DialoguePacing {
    private static let sentenceEnders: Set<Swift.Character> = [".", "!", "?", "…", "~"]
    static let sentencePause: TimeInterval = 0.35

    static func revealInterval(
        after character: Swift.Character,
        next: Swift.Character? = nil,
        inputFinished: Bool = true,
        charactersPerSecond rate: Double
    ) -> TimeInterval {
        let ordinaryInterval = rate > 0 ? 1 / rate : 0
        guard sentenceEnders.contains(character) else { return ordinaryInterval }

        // `?!` 같은 연속 부호는 마지막 부호에서 한 번만 쉬고, `3.14`처럼 바로
        // 글자가 이어지는 점은 문장 경계로 보지 않는다. 다음 글자가 아직 안 왔다면
        // 입력 종료 때만 확정 경계로 취급한다.
        let isConfirmedBoundary: Bool
        if let next {
            isConfirmedBoundary = next.isWhitespace && !sentenceEnders.contains(next)
        } else {
            isConfirmedBoundary = inputFinished
        }
        return ordinaryInterval + (isConfirmedBoundary ? sentencePause : 0)
    }

    static func awaitsBoundaryConfirmation(
        after character: Swift.Character,
        next: Swift.Character?,
        inputFinished: Bool
    ) -> Bool {
        sentenceEnders.contains(character) && next == nil && !inputFinished
    }

    static func confirmedPause(before next: Swift.Character) -> TimeInterval {
        next.isWhitespace ? sentencePause : 0
    }
}

/// 영상통화 한 턴에서 임시로 화면에 붙인 문장을 정확한 메시지 ID로 추적한다.
/// 다른 비동기 메시지가 중간에 들어와도 개수나 배열 끝 위치로 추측하지 않는다.
struct DialogueSubtitleTurn {
    struct Displayed: Equatable {
        let id: Int
        let text: String
    }

    struct Reconciliation: Equatable {
        let removeIDs: [Int]
        let appendTexts: [String]
    }

    private var buffer = DialogueSentenceBuffer()
    private(set) var displayed: [Displayed] = []

    var current: String { buffer.current }

    mutating func append(_ text: String) -> [String] {
        buffer.append(text)
    }

    mutating func finish() -> [String] {
        buffer.finish()
    }

    mutating func recordDisplayed(id: Int, text: String) {
        displayed.append(.init(id: id, text: text))
    }

    func reconciliation(with committed: [String]) -> Reconciliation {
        guard displayed.map(\.text) != committed else {
            return .init(removeIDs: [], appendTexts: [])
        }
        return .init(removeIDs: displayed.map(\.id), appendTexts: committed)
    }

    /// 재시도·취소 시 지워야 할 임시 메시지 ID를 돌려주고 턴 상태를 비운다.
    mutating func cancel() -> [Int] {
        let ids = displayed.map(\.id)
        reset()
        return ids
    }

    /// 정본과 대조가 끝난 뒤 추적 상태만 비운다. 확정 메시지는 지우지 않는다.
    mutating func complete() {
        reset()
    }

    private mutating func reset() {
        buffer.reset()
        displayed.removeAll()
    }
}

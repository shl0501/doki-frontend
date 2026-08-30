import XCTest
@testable import dokilabs

final class DialogueSentenceBufferTests: XCTestCase {
    func testSplitsAtSentenceEnderFollowedByWhitespace() {
        XCTAssertEqual(
            DialogueSentenceBuffer.sentences(in: "안녕! 반가워. 잘 지냈어?"),
            ["안녕!", "반가워.", "잘 지냈어?"]
        )
    }

    func testKeepsConsecutiveEndersInTheSameSentence() {
        XCTAssertEqual(
            DialogueSentenceBuffer.sentences(in: "정말?! 그랬구나!! 다음에 보자."),
            ["정말?!", "그랬구나!!", "다음에 보자."]
        )
    }

    func testDoesNotSplitOrdinaryWhitespaceOrDecimalPoint() {
        XCTAssertEqual(
            DialogueSentenceBuffer.sentences(in: "가격은 3.14 정도야. 괜찮아"),
            ["가격은 3.14 정도야.", "괜찮아"]
        )
    }

    func testStreamingWaitsForBoundaryAndPreservesTailOnFinish() {
        var buffer = DialogueSentenceBuffer()

        XCTAssertEqual(buffer.append("첫 문장이야!"), [])
        XCTAssertEqual(buffer.current, "첫 문장이야!")
        XCTAssertEqual(buffer.append(" 다음"), ["첫 문장이야!"])
        XCTAssertEqual(buffer.current, "다음")
        XCTAssertEqual(buffer.finish(), ["다음"])
        XCTAssertEqual(buffer.current, "")
    }

    func testSubtitleTurnRemovesOnlyItsOwnProvisionalMessages() {
        var turn = DialogueSubtitleTurn()
        turn.recordDisplayed(id: 10, text: "첫 문장이야.")
        turn.recordDisplayed(id: 12, text: "둘째 문장이야.")

        XCTAssertEqual(turn.cancel(), [10, 12])
        XCTAssertTrue(turn.displayed.isEmpty)
    }

    func testSubtitleTurnKeepsMatchingCommitWithoutReplacement() {
        var turn = DialogueSubtitleTurn()
        turn.recordDisplayed(id: 10, text: "첫 문장이야.")
        turn.recordDisplayed(id: 12, text: "둘째 문장이야.")

        XCTAssertEqual(
            turn.reconciliation(with: ["첫 문장이야.", "둘째 문장이야."]),
            .init(removeIDs: [], appendTexts: [])
        )
    }

    func testSubtitleTurnReplacesOnlyTrackedMessagesWhenCommitDiffers() {
        var turn = DialogueSubtitleTurn()
        turn.recordDisplayed(id: 10, text: "초안 문장.")
        turn.recordDisplayed(id: 12, text: "다른 메시지 뒤의 초안.")

        XCTAssertEqual(
            turn.reconciliation(with: ["서버 정본 문장."]),
            .init(removeIDs: [10, 12], appendTexts: ["서버 정본 문장."])
        )
    }

    func testTurnHistoryKeepsUserAndCharacterBubblesFromCurrentTurn() {
        var history = DialogueTurnHistory()

        history.beginTurn()
        history.record(messageID: 1, fromMe: true)
        history.record(messageID: 2, fromMe: false)
        history.record(messageID: 3, fromMe: false)

        XCTAssertEqual(history.messageIDs, [1, 2, 3])

        history.beginTurn()
        history.record(messageID: 4, fromMe: true)
        history.record(messageID: 5, fromMe: false)

        XCTAssertEqual(history.messageIDs, [4, 5])
    }

    func testTurnHistoryRemovesDiscardedDraftBubblesByID() {
        var history = DialogueTurnHistory()
        history.beginTurn()
        history.record(messageID: 10, fromMe: false)
        history.record(messageID: 11, fromMe: false)
        history.record(messageID: 12, fromMe: false)

        history.remove(messageIDs: [10, 12])

        XCTAssertEqual(history.messageIDs, [11])
    }

    func testDiscardingCharacterDraftKeepsUserBubbleInTurnHistory() {
        var history = DialogueTurnHistory()
        var subtitleTurn = DialogueSubtitleTurn()

        history.beginTurn()
        history.record(messageID: 1, fromMe: true)
        history.record(messageID: 2, fromMe: false)
        history.record(messageID: 3, fromMe: false)
        subtitleTurn.recordDisplayed(id: 2, text: "버려질 첫 초안.")
        subtitleTurn.recordDisplayed(id: 3, text: "버려질 둘째 초안.")

        history.remove(messageIDs: subtitleTurn.cancel())

        XCTAssertEqual(history.messageIDs, [1])
    }

    func testSentencePacingAddsAReadablePauseAfterSentenceEnders() {
        let ordinary = DialoguePacing.revealInterval(after: "가", charactersPerSecond: 20)
        let sentenceEnd = DialoguePacing.revealInterval(after: "!", charactersPerSecond: 20)

        XCTAssertEqual(sentenceEnd - ordinary, 0.35, accuracy: 0.001)
    }

    func testSentencePacingPausesOnceAtAConfirmedBoundary() {
        let ordinary = DialoguePacing.revealInterval(after: "가", charactersPerSecond: 20)
        let decimal = DialoguePacing.revealInterval(
            after: ".", next: "1", inputFinished: false, charactersPerSecond: 20
        )
        let firstEnder = DialoguePacing.revealInterval(
            after: "?", next: "!", inputFinished: false, charactersPerSecond: 20
        )
        let finalEnder = DialoguePacing.revealInterval(
            after: "!", next: " ", inputFinished: false, charactersPerSecond: 20
        )

        XCTAssertEqual(decimal, ordinary, accuracy: 0.001)
        XCTAssertEqual(firstEnder, ordinary, accuracy: 0.001)
        XCTAssertEqual(finalEnder - ordinary, 0.35, accuracy: 0.001)
    }

    func testPacerPreservesSentencePauseAcrossSeparateAppendCalls() async {
        var reveals: [(character: String, time: Date)] = []
        let pacer = StreamTextPacer(baseRate: 1_000, catchUpThreshold: 10_000) { character in
            reveals.append((character, Date()))
        }

        pacer.append("끝!")
        while !reveals.contains(where: { $0.character == "!" }) {
            try? await Task.sleep(nanoseconds: 5_000_000)
        }

        pacer.append(" 다음")
        pacer.finishInput()
        await pacer.drain()

        guard
            let punctuation = reveals.first(where: { $0.character == "!" })?.time,
            let boundarySpace = reveals.first(where: { $0.character == " " })?.time
        else {
            return XCTFail("문장 경계 글자가 모두 노출되어야 한다")
        }
        XCTAssertGreaterThanOrEqual(boundarySpace.timeIntervalSince(punctuation), 0.30)
    }

    func testCanonicalSegmentsAreNormalizedBackIntoSentenceBubbles() {
        XCTAssertEqual(
            DialogueSentenceBuffer.sentences(in: ["첫 문장이야. 둘째 문장이야!", " 마지막이야?"]),
            ["첫 문장이야.", "둘째 문장이야!", "마지막이야?"]
        )
    }

    func testEmptyCanonicalCommitRemovesEveryTrackedDraftBubble() {
        var turn = DialogueSubtitleTurn()
        turn.recordDisplayed(id: 20, text: "버려질 초안.")
        turn.recordDisplayed(id: 22, text: "다른 메시지 뒤의 초안.")

        XCTAssertEqual(
            turn.reconciliation(with: []),
            .init(removeIDs: [20, 22], appendTexts: [])
        )
    }

    func testOpeningGenerationRejectsEffectsAfterUserStartsATurn() {
        var generation = DialogueGeneration()
        let opening = generation.token

        generation.invalidate()

        XCTAssertFalse(generation.accepts(opening))
        XCTAssertTrue(generation.accepts(generation.token))
    }
}

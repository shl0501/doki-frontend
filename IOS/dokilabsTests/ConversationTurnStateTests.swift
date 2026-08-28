import XCTest
@testable import dokilabs

final class ConversationTurnStateTests: XCTestCase {
    func testAcceptedBindsIdentityAndReplayIsIdempotent() {
        var state = ConversationTurnState()
        let accepted = envelope(id: 1, .accepted(.init(generationJobId: "job", attempt: 1, executionMode: "inline")))
        XCTAssertEqual(state.reduce(accepted), [.accepted(jobID: "job", attempt: 1, executionMode: "inline")])
        XCTAssertEqual(state.reduce(accepted), [])
        XCTAssertEqual(state.durableCursor, 1)
    }

    func testDraftSequenceAndReset() {
        var state = ConversationTurnState()
        _ = state.reduce(envelope(id: 1, .accepted(.init(generationJobId: "job", attempt: 1, executionMode: "inline"))))
        let first = envelope(id: nil, .draftDelta(.init(generationJobId: "job", attempt: 1, draftId: "d1", seq: 0, text: "A")))
        XCTAssertEqual(state.reduce(first), [.appendDraft(delta: "A", complete: "A")])
        let dup = envelope(id: nil, .draftDelta(.init(generationJobId: "job", attempt: 1, draftId: "d1", seq: 0, text: "A")))
        XCTAssertEqual(state.reduce(dup), [])
        let next = envelope(id: nil, .draftDelta(.init(generationJobId: "job", attempt: 1, draftId: "d1", seq: 1, text: "B")))
        XCTAssertEqual(state.reduce(next), [.appendDraft(delta: "B", complete: "AB")])
        let reset = envelope(id: nil, .draftReset(.init(attempt: 1, discardedDraftId: "d1", reasonCode: "GENERATION_RETRY")))
        XCTAssertEqual(state.reduce(reset), [.clearDraft])
        XCTAssertNil(state.draftID)
    }

    func testDraftGapAndAttemptMismatchRecover() {
        var state = ConversationTurnState()
        _ = state.reduce(envelope(id: 1, .accepted(.init(generationJobId: "job", attempt: 1, executionMode: "inline"))))
        _ = state.reduce(envelope(id: nil, .draftDelta(.init(generationJobId: "job", attempt: 1, draftId: "d1", seq: 0, text: "a"))))
        let gap = envelope(id: nil, .draftDelta(.init(generationJobId: "job", attempt: 1, draftId: "d1", seq: 3, text: "z")))
        XCTAssertEqual(state.reduce(gap), [.clearDraft])
        XCTAssertTrue(state.needsRecovery)
    }

    func testOutputReadyCommitsOnceAndFailedClearsDraft() {
        var state = ConversationTurnState()
        _ = state.reduce(envelope(id: 1, .accepted(.init(generationJobId: "job", attempt: 1, executionMode: "inline"))))
        _ = state.reduce(envelope(id: nil, .draftDelta(.init(generationJobId: "job", attempt: 1, draftId: "d1", seq: 0, text: "hi"))))
        _ = state.reduce(envelope(id: 2, .sentence(.init(generationJobId: "job", attempt: 1, text: "hi"))))
        let ready = envelope(id: 3, .outputReady(.init(generationJobId: "job", attempt: 1, turnNo: 1, segments: [.init(segmentId: "s1", text: "hi")])))
        XCTAssertEqual(state.reduce(ready), [.clearDraft, .commit(segments: ["hi"])])
        XCTAssertEqual(state.reduce(ready), [])
        XCTAssertEqual(state.phase, .succeeded)

        var failedState = ConversationTurnState()
        _ = failedState.reduce(envelope(id: 1, .accepted(.init(generationJobId: "job", attempt: 1, executionMode: "inline"))))
        _ = failedState.reduce(envelope(id: nil, .draftDelta(.init(generationJobId: "job", attempt: 1, draftId: "d1", seq: 0, text: "x"))))
        let failed = envelope(id: 4, .failed(.init(errorCode: "PROVIDER_TIMEOUT", retryable: true)))
        XCTAssertEqual(failedState.reduce(failed), [.clearDraft])
        XCTAssertEqual(failedState.phase, .failed)
        XCTAssertTrue(failedState.retryableFailure)
    }

    func testOlderDurableIDsAreIgnored() {
        var state = ConversationTurnState()
        _ = state.reduce(envelope(id: 5, .accepted(.init(generationJobId: "job", attempt: 1, executionMode: "inline"))))
        let older = envelope(id: 4, .outputReady(.init(generationJobId: "job", attempt: 1, turnNo: 1, segments: [.init(segmentId: "s1", text: "no")])))
        XCTAssertEqual(state.reduce(older), [])
        XCTAssertEqual(state.phase, .open)
    }

    private func envelope(id: Int64?, _ event: ConversationStreamEvent) -> ConversationStreamEnvelope {
        ConversationStreamEnvelope(id: id, event: event)
    }
}

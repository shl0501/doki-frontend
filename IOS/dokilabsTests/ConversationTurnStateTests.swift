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
        XCTAssertEqual(state.reduce(ready), [.commit(segments: ["hi"])])
        XCTAssertNil(state.draftID)
        XCTAssertEqual(state.draftText, "")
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

    func testAssessmentAfterOutputReadyEmitsAffinityOnce() {
        var state = ConversationTurnState()
        _ = state.reduce(envelope(id: 1, .accepted(.init(
            generationJobId: "job", attempt: 1, executionMode: "inline"
        ))))
        _ = state.reduce(envelope(id: 2, .outputReady(.init(
            generationJobId: "job", attempt: 1, turnNo: 1,
            segments: [.init(segmentId: "s1", text: "hi")]
        ))))
        let assessment = ConversationStreamEvent.AssessmentReady(
            generationJobId: "job",
            attempt: 1,
            turnNo: 1,
            affinity: .init(
                score: 12,
                target: 50,
                rulesVersion: "affinity-rules-v1",
                lastTurn: .init(turnNo: 1, turnTotal: 12, topCategory: "CARE")
            )
        )

        XCTAssertEqual(state.reduce(envelope(id: 3, .assessmentReady(assessment))), [.affinity(assessment)])
        XCTAssertTrue(state.assessmentReceived)
        XCTAssertEqual(state.reduce(envelope(id: 3, .assessmentReady(assessment))), [])
    }

    /// `delta` 와 `complete` 는 **같은 글자를 두 번 세는 값**이다.
    ///
    /// 화면에 그릴 때 둘을 함께 쓰면 앞부분이 겹쳐 보인다 — 자막에 `complete` 를
    /// 넣어 두고 완충 큐가 `delta` 를 이어붙이면 "생색은" 이 "생생색은" 이 된다.
    /// 호출부는 이어붙이는 경로(`delta`)나 통째로 갈아끼우는 경로(`complete`) 중
    /// **하나만** 써야 한다. 그 계약을 여기서 못 박는다.
    func testDraftDeltaAndCompleteOverlapSoOnlyOneMayBeDrawn() {
        var state = ConversationTurnState()
        _ = state.reduce(envelope(id: 1, .accepted(.init(generationJobId: "job", attempt: 1, executionMode: "inline"))))

        let first = envelope(id: nil, .draftDelta(.init(generationJobId: "job", attempt: 1, draftId: "d1", seq: 0, text: "생")))
        XCTAssertEqual(state.reduce(first), [.appendDraft(delta: "생", complete: "생")])

        let second = envelope(id: nil, .draftDelta(.init(generationJobId: "job", attempt: 1, draftId: "d1", seq: 1, text: "색은")))
        let effects = state.reduce(second)
        XCTAssertEqual(effects, [.appendDraft(delta: "색은", complete: "생색은")])

        // `complete` 는 누적값이라 이전 `delta` 를 이미 품고 있다.
        guard case .appendDraft(let delta, let complete)? = effects.first else {
            return XCTFail("expected appendDraft")
        }
        XCTAssertTrue(complete.hasSuffix(delta))
        XCTAssertEqual(complete, "생색은")
        // 둘을 더하면 첫 글자가 증식한다. 이 값이 화면에 나가면 안 된다.
        XCTAssertEqual("생" + complete, "생생색은")
    }

    private func envelope(id: Int64?, _ event: ConversationStreamEvent) -> ConversationStreamEnvelope {
        ConversationStreamEnvelope(id: id, event: event)
    }
}

import XCTest
@testable import dokilabs

private actor RecoveryTransport: ConversationStreamTransport {
    var requests: [ConversationTurnRequest] = []
    var cursors: [Int64?] = []
    let failRecovery: Bool
    let cancelPost: Bool
    let alwaysEOF: Bool
    let recoveryStatus: Int
    let terminalFailure: Bool
    let delayedAssessment: Bool
    init(failRecovery: Bool = false, cancelPost: Bool = false, alwaysEOF: Bool = false, recoveryStatus: Int = 503, terminalFailure: Bool = false, delayedAssessment: Bool = false) {
        self.failRecovery = failRecovery
        self.cancelPost = cancelPost
        self.alwaysEOF = alwaysEOF
        self.recoveryStatus = recoveryStatus
        self.terminalFailure = terminalFailure
        self.delayedAssessment = delayedAssessment
    }
    func post(_ request: ConversationTurnRequest) async throws -> ConversationStreamConnection {
        requests.append(request)
        if cancelPost { throw CancellationError() }
        if delayedAssessment { return connection([accepted(), ready()]) }
        if requests.count == 1 || alwaysEOF {
            return connection([accepted()])
        }
        return connection([ready()])
    }
    func events(characterRef: String, turnID: String, afterEventID: Int64?) async throws -> ConversationStreamConnection {
        cursors.append(afterEventID)
        if terminalFailure { return connection([.init(id: 2, event: .failed(.init(errorCode: "PERMANENT_FAILURE", retryable: false)))]) }
        if failRecovery { throw ConversationStreamAPI.StreamError.server(status: recoveryStatus, code: recoveryStatus == 503 ? "CHAT_STREAM_CAPACITY_EXCEEDED" : "INVALID_REQUEST") }
        if delayedAssessment { return connection([assessment()]) }
        return connection([ready()])
    }
    func snapshot() -> ([ConversationTurnRequest], [Int64?]) { (requests, cursors) }
    private func ready() -> ConversationStreamEnvelope {
        .init(id: 2, event: .outputReady(.init(generationJobId: "job", attempt: 1, turnNo: 1,
            segments: [.init(segmentId: "s1", text: "완료")])) )
    }
    private func accepted() -> ConversationStreamEnvelope {
        .init(id: 1, event: .accepted(.init(generationJobId: "job", attempt: 1, executionMode: "inline")))
    }
    private func assessment() -> ConversationStreamEnvelope {
        .init(id: 3, event: .assessmentReady(.init(
            generationJobId: "job", attempt: 1, turnNo: 1,
            affinity: .init(
                score: 12, target: 50, rulesVersion: "affinity-rules-v1",
                lastTurn: .init(turnNo: 1, turnTotal: 12, topCategory: "CARE")
            )
        )))
    }
    private func connection(_ frames: [ConversationStreamEnvelope]) -> ConversationStreamConnection {
        .init(turnID: "turn", events: AsyncThrowingStream { continuation in
            for frame in frames { continuation.yield(frame) }
            continuation.finish()
        })
    }
}

final class ConversationTurnRecoveryTests: XCTestCase {
    private let request = ConversationTurnRequest(characterRef: "character", message: "hello", clientMessageID: "immutable-key", ttsClientID: "voice-channel")

    @MainActor func testAcceptedEOFRecoversSameTurnAndDurableCursor() async throws {
        let transport = RecoveryTransport()
        var effects: [ConversationTurnEffect] = []
        try await ConversationTurnStream(transport: transport, sleep: { _ in }, jitter: { 0 }).run(request: request) { effects.append($0) }
        let (posts, cursors) = await transport.snapshot()
        XCTAssertEqual(posts, [request])
        XCTAssertEqual(cursors, [1])
        XCTAssertEqual(effects.filter { if case .commit = $0 { return true }; return false }.count, 1)
    }

    @MainActor func testAwaitedAssessmentRecoversAfterOutputReadyEOF() async throws {
        let transport = RecoveryTransport(delayedAssessment: true)
        var effects: [ConversationTurnEffect] = []
        try await ConversationTurnStream(
            transport: transport, sleep: { _ in }, jitter: { 0 }, awaitAssessment: true
        ).run(request: request) { effects.append($0) }

        let (posts, cursors) = await transport.snapshot()
        XCTAssertEqual(posts, [request])
        XCTAssertEqual(cursors, [2])
        XCTAssertEqual(effects.filter { if case .affinity = $0 { return true }; return false }.count, 1)
        XCTAssertFalse(effects.contains(.clearDraft))
    }

    @MainActor func testBusyRecoveryRetriesOriginalRequestWithoutNewKey() async throws {
        let transport = RecoveryTransport(failRecovery: true)
        try await ConversationTurnStream(transport: transport, sleep: { _ in }, jitter: { 0 }).run(request: request) { _ in }
        let (posts, cursors) = await transport.snapshot()
        XCTAssertEqual(posts, [request, request])
        XCTAssertEqual(cursors, [1])
    }

    @MainActor func testCancellationNeverStartsAnotherPost() async {
        let transport = RecoveryTransport(cancelPost: true)
        do {
            try await ConversationTurnStream(transport: transport, sleep: { _ in }, jitter: { 0 }).run(request: request) { _ in }
            XCTFail("cancellation must propagate")
        } catch is CancellationError {} catch { XCTFail("unexpected cancellation error") }
        let (posts, cursors) = await transport.snapshot()
        XCTAssertEqual(posts, [request])
        XCTAssertTrue(cursors.isEmpty)
    }

    @MainActor func testRepeatedRecoverySaturationRemainsBounded() async {
        let transport = RecoveryTransport(failRecovery: true, alwaysEOF: true)
        do {
            try await ConversationTurnStream(transport: transport, sleep: { _ in }, jitter: { 0 }, maxPosts: 3).run(request: request) { _ in }
            XCTFail("bounded retries must exhaust")
        } catch ConversationStreamAPI.StreamError.server(let status, let code) {
            XCTAssertEqual(status, 503)
            XCTAssertEqual(code, "STREAM_RETRY_EXHAUSTED")
        } catch { XCTFail("unexpected error") }
        let (posts, _) = await transport.snapshot()
        XCTAssertEqual(posts, [request, request, request])
    }

    @MainActor func testNonretryableRecoveryErrorDoesNotPostAgain() async {
        let transport = RecoveryTransport(failRecovery: true, recoveryStatus: 400)
        do {
            try await ConversationTurnStream(transport: transport, sleep: { _ in }, jitter: { 0 }).run(request: request) { _ in }
            XCTFail("invalid request must propagate")
        } catch ConversationStreamAPI.StreamError.server(let status, _) {
            XCTAssertEqual(status, 400)
        } catch { XCTFail("unexpected error") }
        let (posts, _) = await transport.snapshot()
        XCTAssertEqual(posts, [request])
    }

    @MainActor func testNonretryableRecoveryTerminalDoesNotPostAgain() async {
        let transport = RecoveryTransport(terminalFailure: true)
        do {
            try await ConversationTurnStream(transport: transport, sleep: { _ in }, jitter: { 0 }).run(request: request) { _ in }
            XCTFail("permanent terminal failure must propagate")
        } catch ConversationStreamAPI.StreamError.server(let status, let code) {
            XCTAssertEqual(status, 200)
            XCTAssertEqual(code, "FAILED")
        } catch { XCTFail("unexpected error") }
        let (posts, cursors) = await transport.snapshot()
        XCTAssertEqual(posts, [request])
        XCTAssertEqual(cursors, [1])
    }

}

import XCTest
@testable import dokilabs

final class ConversationStreamAPITests: XCTestCase {
    func testFallbackIsOnlyExplicitlyUnsupported() {
        XCTAssertTrue(ConversationStreamAPI.StreamError.notEnabled.shouldFallBack)
        XCTAssertTrue(ConversationStreamAPI.StreamError.server(status: 404, code: nil).shouldFallBack)
        XCTAssertTrue(ConversationStreamAPI.StreamError.server(status: 409, code: "CHAT_STREAM_NOT_AVAILABLE").shouldFallBack)
        XCTAssertFalse(ConversationStreamAPI.StreamError.server(status: 409, code: "GENERATION_IN_PROGRESS").shouldFallBack)
        XCTAssertFalse(ConversationStreamAPI.StreamError.server(status: 409, code: "ASSESSMENT_BACKLOG").shouldFallBack)
        XCTAssertFalse(ConversationStreamAPI.StreamError.server(status: 429, code: "GENERATION_CAPACITY_EXCEEDED").shouldFallBack)
        XCTAssertFalse(ConversationStreamAPI.StreamError.server(status: 503, code: "CHAT_STREAM_CAPACITY_EXCEEDED").shouldFallBack)
    }

    func testRetryableBusyErrorsRetryTheSameStream() {
        XCTAssertTrue(ConversationStreamAPI.StreamError.server(status: 409, code: "GENERATION_IN_PROGRESS").shouldRetryStream)
        XCTAssertTrue(ConversationStreamAPI.StreamError.server(status: 409, code: "ASSESSMENT_BACKLOG").shouldRetryStream)
        XCTAssertTrue(ConversationStreamAPI.StreamError.server(status: 429, code: "GENERATION_CAPACITY_EXCEEDED").shouldRetryStream)
        XCTAssertTrue(ConversationStreamAPI.StreamError.server(status: 503, code: "CHAT_STREAM_CAPACITY_EXCEEDED").shouldRetryStream)
        XCTAssertTrue(ConversationStreamAPI.StreamError.server(status: 502, code: nil).shouldRetryStream)
        XCTAssertFalse(ConversationStreamAPI.StreamError.server(status: 400, code: "PROVIDER_REQUEST_REJECTED").shouldRetryStream)
        XCTAssertFalse(ConversationStreamAPI.StreamError.notEnabled.shouldRetryStream)
    }

    func testTurnRequestHasNoDefaultClientMessageID() {
        let request = ConversationTurnRequest(characterRef: "lee", message: "hi", clientMessageID: "id-1", ttsClientID: "tts")
        XCTAssertEqual(request.clientMessageID, "id-1")
        XCTAssertEqual(request.ttsClientID, "tts")
    }

    func testDraftDeltaHasNoDurableIDAndOutputReadyRequiresOne() throws {
        let transport = LiveConversationStreamTransport()
        let draft = SSEFrame(
            event: "draft_delta",
            id: nil,
            data: Data("{\"generationJobId\":\"job\",\"attempt\":1,\"draftId\":\"d1\",\"seq\":0,\"text\":\"hi\"}".utf8)
        )
        let draftEnvelope = try transport.envelope(from: draft)
        XCTAssertNil(draftEnvelope.id)
        guard case .draftDelta(let payload) = draftEnvelope.event else {
            return XCTFail("expected draft")
        }
        XCTAssertEqual(payload.seq, 0)
        XCTAssertEqual(payload.text, "hi")

        let readyMissingID = SSEFrame(
            event: "output_ready",
            id: nil,
            data: Data("{\"generationJobId\":\"job\",\"attempt\":1,\"turnNo\":1,\"segments\":[{\"segmentId\":\"s1\",\"text\":\"hi\"}]}".utf8)
        )
        XCTAssertThrowsError(try transport.envelope(from: readyMissingID))
    }

    func testUnknownEventsAreIgnoredAndMalformedKnownEventsFail() throws {
        let transport = LiveConversationStreamTransport()
        let ignored = try transport.envelope(from: SSEFrame(event: "audio", id: 3, data: Data("{}".utf8)))
        guard case .ignored = ignored.event else { return XCTFail("expected ignored") }
        XCTAssertThrowsError(try transport.envelope(from: SSEFrame(event: "accepted", id: 1, data: Data("{}".utf8))))
    }
}

import XCTest
@testable import dokilabs

final class ConversationStreamAPITests: XCTestCase {
    func testUnavailableHereIsOnlyExplicitlyUnsupported() {
        XCTAssertTrue(ConversationStreamAPI.StreamError.notEnabled.isUnavailableHere)
        XCTAssertTrue(ConversationStreamAPI.StreamError.server(status: 404, code: nil).isUnavailableHere)
        XCTAssertTrue(ConversationStreamAPI.StreamError.server(status: 409, code: "CHAT_STREAM_NOT_AVAILABLE").isUnavailableHere)
        XCTAssertFalse(ConversationStreamAPI.StreamError.server(status: 409, code: "GENERATION_IN_PROGRESS").isUnavailableHere)
        XCTAssertFalse(ConversationStreamAPI.StreamError.server(status: 409, code: "ASSESSMENT_BACKLOG").isUnavailableHere)
        XCTAssertFalse(ConversationStreamAPI.StreamError.server(status: 429, code: "GENERATION_CAPACITY_EXCEEDED").isUnavailableHere)
        XCTAssertFalse(ConversationStreamAPI.StreamError.server(status: 503, code: "CHAT_STREAM_CAPACITY_EXCEEDED").isUnavailableHere)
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

    /// 오프닝은 유저 발화가 없다. 서버 스키마가 추가 필드를 거부하므로 몸통에서
    /// `message` 와 `client_message_id` 가 빠져야 한다.
    func testOpeningRequestCarriesNoUserTurnFields() {
        let request = ConversationTurnRequest.opening(characterRef: "lee", ttsClientID: "tts")
        XCTAssertEqual(request.kind, .opening)
        XCTAssertNil(request.message)
        XCTAssertNil(request.clientMessageID)
        XCTAssertEqual(request.ttsClientID, "tts")
        XCTAssertEqual(request.characterRef, "lee")
    }

    /// 일반 발화는 기본이 `message` 경로다. 오프닝 분기가 새는지 본다.
    func testMessageRequestKeepsMessageKind() {
        let request = ConversationTurnRequest(
            characterRef: "lee", message: "hi", clientMessageID: "id-1", ttsClientID: nil
        )
        XCTAssertEqual(request.kind, .message)
    }

    /// 이미 대화가 시작된 방이면 첫 마디를 넣을 자리가 없다. 재시도해도 결과가 같으니
    /// 조용히 넘어가야지, 스트림을 다시 열면 안 된다.
    func testOpeningUnavailableIsUnavailableHereAndDoesNotRetry() {
        let error = ConversationStreamAPI.StreamError.notAvailable
        XCTAssertTrue(error.isUnavailableHere)
        XCTAssertFalse(error.shouldRetryStream)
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

        // 저작된 첫 마디는 소리 주소를 같이 싣는다. 없는 프레임(일반 턴·구 서버)은 nil 이다.
        let readyWithAudio = SSEFrame(
            event: "output_ready",
            id: 7,
            data: Data("{\"generationJobId\":\"job\",\"attempt\":1,\"turnNo\":0,\"segments\":[{\"segmentId\":\"s1\",\"text\":\"hi\"}],\"source\":\"pinned\",\"audioRef\":\"characters/2/openings/stage-1.mp3\",\"audioUrl\":\"https://cdn.example.test/characters/2/openings/stage-1.mp3\"}".utf8)
        )
        guard case .outputReady(let withAudio) = try transport.envelope(from: readyWithAudio).event else {
            return XCTFail("expected output_ready")
        }
        XCTAssertEqual(withAudio.audioURL, URL(string: "https://cdn.example.test/characters/2/openings/stage-1.mp3"))
        guard case .outputReady(let withoutAudio) = try transport.envelope(from: SSEFrame(
            event: "output_ready",
            id: 8,
            data: Data("{\"generationJobId\":\"job\",\"attempt\":1,\"turnNo\":1,\"segments\":[{\"segmentId\":\"s1\",\"text\":\"hi\"}]}".utf8)
        )).event else {
            return XCTFail("expected output_ready")
        }
        XCTAssertNil(withoutAudio.audioURL)
    }

    func testUnknownEventsAreIgnoredAndMalformedKnownEventsFail() throws {
        let transport = LiveConversationStreamTransport()
        let ignored = try transport.envelope(from: SSEFrame(event: "audio", id: 3, data: Data("{}".utf8)))
        guard case .ignored = ignored.event else { return XCTFail("expected ignored") }
        XCTAssertThrowsError(try transport.envelope(from: SSEFrame(event: "accepted", id: 1, data: Data("{}".utf8))))
    }

    func testAssessmentReadyDecodesAbsoluteScoreAndTurnDelta() throws {
        let transport = LiveConversationStreamTransport()
        let frame = SSEFrame(
            event: "assessment_ready",
            id: 9,
            data: Data("""
            {"generationJobId":"job","attempt":1,"turnNo":2,"affinity":{"score":24,"target":50,"rulesVersion":"affinity-rules-v1","categoryTotals":{"CARE":12},"lastTurn":{"turnNo":2,"turnTotal":8,"topCategory":"CARE","gains":[],"penalty":0}}}
            """.utf8)
        )
        guard case .assessmentReady(let assessment) = try transport.envelope(from: frame).event else {
            return XCTFail("expected assessment_ready")
        }
        XCTAssertEqual(assessment.affinity.score, 24)
        XCTAssertEqual(assessment.affinity.target, 50)
        XCTAssertEqual(assessment.affinity.lastTurn?.turnTotal, 8)
        XCTAssertEqual(assessment.affinity.lastTurn?.topCategory, "CARE")
    }
}

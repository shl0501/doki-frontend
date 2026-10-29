import Foundation

/// 확정된 캐릭터 답변을 보고 서버가 만든 다음 발화 후보 한 줄.
struct ReplySuggestionItem: Decodable, Identifiable, Equatable, Sendable {
    let id: String
    let text: String
}

private struct ReplySuggestionsResponse: Decodable {
    let status: String
    let turnId: String?
    let suggestions: [ReplySuggestionItem]?
    let retryAfterMs: Int?
}

/// 추천 답변 public API. 추천은 보조 기능이므로 네트워크·구버전 서버 오류가 대화를 막지 않는다.
enum ReplySuggestionsAPI {
    static func load(characterRef: String, turnID: String) async -> [ReplySuggestionItem] {
        let deadline = Date().addingTimeInterval(3)
        var response = try? await fetch(characterRef: characterRef, turnID: turnID, method: "POST")
        var firstPoll = true

        while !Task.isCancelled, Date() < deadline {
            if let response {
                guard response.turnId == turnID else { return [] }
                switch response.status {
                case "ready":
                    let valid = (response.suggestions ?? []).filter {
                        !$0.id.isEmpty && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    }
                    return valid.count == 3 ? valid : []
                case "generating":
                    break
                default:
                    return []
                }
            }

            let remaining = deadline.timeIntervalSinceNow
            guard remaining > 0 else { break }
            let baseDelay = firstPoll ? 250 : 500
            let requested = Double(max(baseDelay, response?.retryAfterMs ?? 0)) / 1_000
            let delay = min(max(requested, 0.1), remaining)
            do {
                try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            } catch {
                return []
            }
            firstPoll = false
            response = try? await fetch(characterRef: characterRef, turnID: turnID, method: "GET")
        }
        return []
    }

    private static func fetch(characterRef: String, turnID: String, method: String) async throws -> ReplySuggestionsResponse {
        await GuestSession.ensure()
        let path = "/api/v1/conversations/\(characterRef)/turns/\(turnID)/reply-suggestions"
        var request = URLRequest(url: AppConfig.apiBaseURL.appending(path: path))
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        if method == "POST" {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = Data("{}".utf8)
        }
        if let token = TokenStore.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.timeoutInterval = 3
        let (data, rawResponse) = try await URLSession.shared.data(for: request)
        guard let http = rawResponse as? HTTPURLResponse, http.statusCode == 200 || http.statusCode == 202 else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(ReplySuggestionsResponse.self, from: data)
    }
}

struct ConversationTurnRequest: Equatable, Sendable {
    /// 이 요청이 유저 발화인지, 캐릭터가 먼저 여는 첫 마디인지.
    ///
    /// 두 endpoint 는 같은 SSE 프레임을 흘려보내므로 아래 계층은 전부 공유한다.
    /// 다른 것은 경로와 몸통뿐이라 전송 계층에서만 갈라진다.
    enum Kind: Equatable, Sendable {
        case message
        case opening
    }

    var kind: Kind = .message
    let characterRef: String
    /// 오프닝은 유저 발화가 없다. 서버 스키마가 추가 필드를 거부해서 생략해야 한다.
    let message: String?
    let clientMessageID: String?
    let ttsClientID: String?
    /// 통화 카메라가 폰 안에서 본 관찰(관찰 계약 v1). 카메라가 꺼져 있으면 nil.
    ///
    /// 사용자 발화 턴에만 싣는다 — 오프닝 스키마는 추가 필드를 거부한다. 요청 값에 묶여
    /// 있어서 재시도·복구가 같은 요청을 다시 보낼 때 같은 관찰이 그대로 간다.
    let observation: ObservationPayload?
    /// 이 발화 전에 캐릭터가 먼저 건넨 한마디의 서명 토큰(`/calls/{id}/reaction`). 다음 답이 그 말을 안다.
    var asides: [String] = []

    init(
        kind: Kind = .message,
        characterRef: String,
        message: String?,
        clientMessageID: String?,
        ttsClientID: String?,
        observation: ObservationPayload? = nil
    ) {
        self.kind = kind
        self.characterRef = characterRef
        self.message = message
        self.clientMessageID = clientMessageID
        self.ttsClientID = ttsClientID
        self.observation = kind == .message ? observation : nil
    }

    /// 캐릭터가 먼저 말을 거는 turn 0.
    static func opening(characterRef: String, ttsClientID: String? = nil) -> Self {
        Self(
            kind: .opening,
            characterRef: characterRef,
            message: nil,
            clientMessageID: nil,
            ttsClientID: ttsClientID
        )
    }
}

struct ConversationStreamEnvelope: Equatable, Sendable {
    let id: Int64?
    let event: ConversationStreamEvent
}

enum ConversationStreamEvent: Equatable, Sendable {
    case accepted(Accepted)
    case draftDelta(DraftDelta)
    case draftReset(DraftReset)
    case sentence(Sentence)
    case outputReady(OutputReady)
    case assessmentReady(AssessmentReady)
    case failed(StreamFailure)
    case ignored

    struct Accepted: Equatable, Sendable, Decodable {
        let generationJobId: String
        let attempt: Int
        let executionMode: String
    }

    struct DraftDelta: Equatable, Sendable, Decodable {
        let generationJobId: String
        let attempt: Int
        let draftId: String
        let seq: Int
        let text: String
    }

    struct DraftReset: Equatable, Sendable, Decodable {
        let attempt: Int
        let discardedDraftId: String
        let reasonCode: String
    }

    struct Sentence: Equatable, Sendable, Decodable {
        let generationJobId: String
        let attempt: Int
        let text: String
    }

    struct OutputReady: Equatable, Sendable, Decodable {
        let generationJobId: String
        let attempt: Int
        let turnNo: Int
        let segments: [Segment]
        /// 저작된 첫 마디(turn 0)의 소리 주소. 서버가 콘텐츠의 미디어 키를 CDN 주소로 풀어 준다.
        /// 일반 턴과 생성 오프닝에는 없다 — 그 소리는 회선으로 온다. 옵셔널이라 구 서버도 디코딩되고,
        /// `var` 라 memberwise init 에서 생략할 수 있다(기존 테스트 호출 유지).
        var audioUrl: String? = nil

        var audioURL: URL? { audioUrl.flatMap(URL.init(string:)) }

        struct Segment: Equatable, Sendable, Decodable {
            let segmentId: String
            let text: String
        }
    }

    struct StreamFailure: Equatable, Sendable, Decodable {
        let errorCode: String
        let retryable: Bool
    }

    struct AssessmentReady: Equatable, Sendable, Decodable {
        let generationJobId: String
        let attempt: Int
        let turnNo: Int
        let affinity: Affinity

        struct Affinity: Equatable, Sendable, Decodable {
            let score: Int
            let target: Int
            let rulesVersion: String?
            let lastTurn: LastTurn?
        }

        struct LastTurn: Equatable, Sendable, Decodable {
            let turnNo: Int
            let turnTotal: Int
            let topCategory: String?
        }
    }
}

struct ConversationStreamConnection {
    let turnID: String?
    let events: AsyncThrowingStream<ConversationStreamEnvelope, Error>
}

protocol ConversationStreamTransport: Sendable {
    func post(_ request: ConversationTurnRequest) async throws -> ConversationStreamConnection
    func events(characterRef: String, turnID: String, afterEventID: Int64?) async throws -> ConversationStreamConnection
}

enum ConversationStreamAPI {
    enum Event {
        case draftDelta(String)
        case draftReset
        case sentence(String)
        case outputReady(segments: [String])
        case failed(code: String?)
    }

    enum StreamError: LocalizedError {
        case notAvailable
        case notEnabled
        case server(status: Int, code: String?)
        case protocolViolation(String)

        var errorDescription: String? {
            switch self {
            case .notAvailable, .notEnabled:
                return "This character does not support live chat."
            case .server(_, let code):
                return code ?? "Could not connect to the conversation server."
            case .protocolViolation:
                return "The conversation stream was damaged."
            }
        }

        /// 이 방에서는 영영 안 되는 것들(스트림 꺼짐·위임 대상 아님·오프닝 자리 없음).
        /// 재접속해도 결과가 같아서 턴 러너가 재시도하지 않고 바로 부르는 쪽에 돌려준다.
        var isUnavailableHere: Bool {
            switch self {
            case .notEnabled, .notAvailable: return true
            case .server(let status, let code):
                return status == 404 || code == "CHAT_STREAM_NOT_AVAILABLE"
            default: return false
            }
        }

        /// 크레딧이 모자라 서버가 턴을 받지 않았다(402). 다시 보내도 같다 — 충전이 먼저다.
        var isInsufficientCredit: Bool {
            if case .server(let status, let code) = self {
                return status == 402 && code == InsufficientCreditError.code
            }
            return false
        }

        var shouldRetryStream: Bool {
            switch self {
            case .server(let status, let code):
                if ["GENERATION_IN_PROGRESS", "ASSESSMENT_BACKLOG", "GENERATION_CAPACITY_EXCEEDED", "CHAT_STREAM_CAPACITY_EXCEEDED", "UNEXPECTED_EOF"].contains(code) {
                    return true
                }
                if status >= 500 && status < 600 { return true }
                return false
            default:
                return false
            }
        }
    }

    static var live: ConversationStreamTransport { LiveConversationStreamTransport() }

    static func send(
        characterRef: String,
        message: String,
        clientMessageID: String = UUID().uuidString,
        ttsClientID: String? = nil
    ) -> AsyncThrowingStream<Event, Error> {
        let request = ConversationTurnRequest(
            characterRef: characterRef,
            message: message,
            clientMessageID: clientMessageID,
            ttsClientID: ttsClientID
        )
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let connection = try await live.post(request)
                    for try await envelope in connection.events {
                        if let legacy = legacyEvent(envelope.event) {
                            continuation.yield(legacy)
                        }
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private static func legacyEvent(_ event: ConversationStreamEvent) -> Event? {
        switch event {
        case .draftDelta(let delta): return .draftDelta(delta.text)
        case .draftReset: return .draftReset
        case .sentence(let sentence): return .sentence(sentence.text)
        case .outputReady(let ready): return .outputReady(segments: ready.segments.map(\.text).filter { !$0.isEmpty })
        case .failed(let failure): return .failed(code: failure.errorCode)
        case .accepted, .assessmentReady, .ignored: return nil
        }
    }
}

struct LiveConversationStreamTransport: ConversationStreamTransport {
    var session: URLSession = .shared
    private let decoder = JSONDecoder()

    func post(_ request: ConversationTurnRequest) async throws -> ConversationStreamConnection {
        await GuestSession.ensure()
        // 발화가 없으면 오프닝 경로다. 프레임 형식은 같아서 아래는 전부 공유한다.
        let path = request.kind == .opening
            ? "/api/v1/conversations/\(request.characterRef)/opening:stream"
            : "/api/v1/conversations/\(request.characterRef)/messages:stream"
        let url = AppConfig.apiBaseURL.appending(path: path)
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        if let token = TokenStore.accessToken {
            urlRequest.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        urlRequest.httpBody = try JSONSerialization.data(withJSONObject: Self.body(for: request))
        urlRequest.timeoutInterval = 30
        return try await open(urlRequest)
    }

    /// 요청 몸통. 오프닝에는 사용자 턴 필드(`message`·`client_message_id`·`observation`)를 넣지 않는다.
    static func body(for request: ConversationTurnRequest) -> [String: Any] {
        var body: [String: Any] = [:]
        if let message = request.message { body["message"] = message }
        if let clientMessageID = request.clientMessageID { body["client_message_id"] = clientMessageID }
        if let ttsClientID = request.ttsClientID { body["tts_client_id"] = ttsClientID }
        if request.kind == .message, let observation = request.observation?.jsonObject {
            body["observation"] = observation
        }
        if request.kind == .message, !request.asides.isEmpty {
            body["asides"] = Array(request.asides.prefix(3))
        }
        return body
    }

    func events(characterRef: String, turnID: String, afterEventID: Int64?) async throws -> ConversationStreamConnection {
        await GuestSession.ensure()
        let url = AppConfig.apiBaseURL.appending(path: "/api/v1/conversations/\(characterRef)/turns/\(turnID)/events")
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "GET"
        urlRequest.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        if let token = TokenStore.accessToken {
            urlRequest.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let afterEventID {
            urlRequest.setValue(String(afterEventID), forHTTPHeaderField: "Last-Event-ID")
        }
        urlRequest.timeoutInterval = 30
        return try await open(urlRequest)
    }

    private func open(_ request: URLRequest) async throws -> ConversationStreamConnection {
        let (bytes, response) = try await session.bytes(for: request)
        try await throwIfNeeded(response, bytes: bytes)
        let turnID = turnID(from: response)
        let events = stream(from: bytes)
        return ConversationStreamConnection(turnID: turnID, events: events)
    }

    private func stream(from bytes: URLSession.AsyncBytes) -> AsyncThrowingStream<ConversationStreamEnvelope, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                var decoder = ConversationSSEDecoder()
                do {
                    var buffer = Data()
                    for try await byte in bytes {
                        buffer.append(byte)
                        if buffer.count >= 4096 || byte == 0x0A {
                            for frame in try decoder.feed(buffer) {
                                continuation.yield(try envelope(from: frame))
                            }
                            buffer.removeAll(keepingCapacity: true)
                        }
                    }
                    if !buffer.isEmpty {
                        for frame in try decoder.feed(buffer) {
                            continuation.yield(try envelope(from: frame))
                        }
                    }
                    decoder.finish()
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func envelope(from frame: SSEFrame) throws -> ConversationStreamEnvelope {
        guard let name = frame.event else {
            return ConversationStreamEnvelope(id: frame.id, event: .ignored)
        }
        let data = frame.data ?? Data("{}".utf8)
        switch name {
        case "accepted":
            return ConversationStreamEnvelope(id: try requireID(frame.id, name), event: .accepted(try decode(data)))
        case "draft_delta":
            let payload: ConversationStreamEvent.DraftDelta = try decode(data)
            try require(payload.generationJobId, payload.draftId, payload.text, attempt: payload.attempt, seq: payload.seq)
            return ConversationStreamEnvelope(id: frame.id, event: .draftDelta(payload))
        case "draft_reset":
            let payload: ConversationStreamEvent.DraftReset = try decode(data)
            try require(payload.discardedDraftId, payload.reasonCode, attempt: payload.attempt)
            return ConversationStreamEnvelope(id: frame.id, event: .draftReset(payload))
        case "sentence":
            let payload: ConversationStreamEvent.Sentence = try decode(data)
            try require(payload.generationJobId, payload.text, attempt: payload.attempt)
            return ConversationStreamEnvelope(id: try requireID(frame.id, name), event: .sentence(payload))
        case "output_ready":
            let payload: ConversationStreamEvent.OutputReady = try decode(data)
            try require(payload.generationJobId, attempt: payload.attempt)
            if payload.segments.contains(where: { $0.segmentId.isEmpty || $0.text.isEmpty }) {
                throw ConversationStreamAPI.StreamError.protocolViolation(name)
            }
            return ConversationStreamEnvelope(id: try requireID(frame.id, name), event: .outputReady(payload))
        case "assessment_ready":
            let payload: ConversationStreamEvent.AssessmentReady = try decode(data)
            try require(payload.generationJobId, attempt: payload.attempt)
            guard payload.turnNo >= 0,
                  (0...100).contains(payload.affinity.score),
                  (1...100).contains(payload.affinity.target),
                  payload.affinity.lastTurn.map({ $0.turnNo >= 0 }) ?? true else {
                throw ConversationStreamAPI.StreamError.protocolViolation(name)
            }
            return ConversationStreamEnvelope(
                id: try requireID(frame.id, name),
                event: .assessmentReady(payload)
            )
        case "failed":
            let payload: ConversationStreamEvent.StreamFailure = try decode(data)
            try require(payload.errorCode)
            return ConversationStreamEnvelope(id: try requireID(frame.id, name), event: .failed(payload))
        default:
            return ConversationStreamEnvelope(id: frame.id, event: .ignored)
        }
    }

    private func decode<T: Decodable>(_ data: Data) throws -> T {
        do { return try decoder.decode(T.self, from: data) }
        catch { throw ConversationStreamAPI.StreamError.protocolViolation(String(describing: T.self)) }
    }

    private func requireID(_ id: Int64?, _ name: String) throws -> Int64 {
        guard let id, id >= 0 else { throw ConversationStreamAPI.StreamError.protocolViolation(name) }
        return id
    }

    private func require(_ values: String..., attempt: Int = 1, seq: Int? = nil) throws {
        if values.contains(where: \.isEmpty) || attempt < 1 || (seq ?? 0) < 0 {
            throw ConversationStreamAPI.StreamError.protocolViolation("payload")
        }
    }

    private func turnID(from response: URLResponse) -> String? {
        guard let http = response as? HTTPURLResponse else { return nil }
        let key = http.allHeaderFields.keys.first { String(describing: $0).lowercased() == "x-chat-turn-id" }
        guard let key else { return nil }
        return http.allHeaderFields[key] as? String
    }

    /// 409 는 두 갈래다 — 이 방에서 영영 안 되는 것과, 잠시 뒤면 되는 것.
    ///
    /// 관계 평가가 밀리면 서버가 `ASSESSMENT_BACKLOG` 로 새 턴을 잠시 막는다. 이건
    /// "지금은 말고"라서 같은 요청으로 다시 열면 된다. 상태 코드만으로는 못 가르고
    /// 몸통의 code 를 봐야 한다.
    private func throwIfNeeded(_ response: URLResponse, bytes: URLSession.AsyncBytes) async throws {
        guard let http = response as? HTTPURLResponse else {
            throw ConversationStreamAPI.StreamError.server(status: -1, code: nil)
        }
        if http.statusCode == 200 { return }
        if http.statusCode == 404 { throw ConversationStreamAPI.StreamError.notEnabled }
        let code = await errorCode(from: bytes)
        if code == "CHAT_STREAM_NOT_AVAILABLE" { throw ConversationStreamAPI.StreamError.notAvailable }
        // 이미 대화가 시작된 방이면 첫 마디를 넣을 자리가 없다. 재시도해도 같다.
        if code == "OPENING_NOT_AVAILABLE" { throw ConversationStreamAPI.StreamError.notAvailable }
        throw ConversationStreamAPI.StreamError.server(status: http.statusCode, code: code)
    }

    /// 오류 몸통의 `detail.error.code`. 스트림이 아니라 JSON 한 덩이로 온다.
    private func errorCode(from bytes: URLSession.AsyncBytes) async -> String? {
        var data = Data()
        // 오류 몸통은 짧다. 상한을 둬서 서버가 이상하게 길게 보내도 여기서 멈추지 않는다.
        do {
            for try await byte in bytes {
                data.append(byte)
                if data.count > 8192 { break }
            }
        } catch {
            // 몸통을 다 못 읽어도 상태 코드만으로 분기할 수 있다.
        }
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let detail = root["detail"] as? [String: Any]
        let error = detail?["error"] as? [String: Any]
        return error?["code"] as? String ?? detail?["code"] as? String
    }
}

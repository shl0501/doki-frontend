import Foundation

struct ConversationTurnRequest: Equatable, Sendable {
    let characterRef: String
    let message: String
    let clientMessageID: String
    let ttsClientID: String?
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

        struct Segment: Equatable, Sendable, Decodable {
            let segmentId: String
            let text: String
        }
    }

    struct StreamFailure: Equatable, Sendable, Decodable {
        let errorCode: String
        let retryable: Bool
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

        var shouldFallBack: Bool {
            switch self {
            case .notEnabled: return true
            case .server(let status, let code):
                return status == 404 || code == "CHAT_STREAM_NOT_AVAILABLE"
            default: return false
            }
        }

        var shouldRetryStream: Bool {
            switch self {
            case .server(let status, let code):
                if ["GENERATION_IN_PROGRESS", "ASSESSMENT_BACKLOG", "GENERATION_CAPACITY_EXCEEDED", "CHAT_STREAM_CAPACITY_EXCEEDED"].contains(code) {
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
        case .accepted, .ignored: return nil
        }
    }
}

struct LiveConversationStreamTransport: ConversationStreamTransport {
    var session: URLSession = .shared
    private let decoder = JSONDecoder()

    func post(_ request: ConversationTurnRequest) async throws -> ConversationStreamConnection {
        await GuestSession.ensure()
        let url = AppConfig.apiBaseURL.appending(path: "/api/v1/conversations/\(request.characterRef)/messages:stream")
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        if let token = TokenStore.accessToken {
            urlRequest.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        var body: [String: Any] = ["message": request.message, "client_message_id": request.clientMessageID]
        if let ttsClientID = request.ttsClientID { body["tts_client_id"] = ttsClientID }
        urlRequest.httpBody = try JSONSerialization.data(withJSONObject: body)
        urlRequest.timeoutInterval = 30
        return try await open(urlRequest)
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
        try throwIfNeeded(response)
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

    private func throwIfNeeded(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else {
            throw ConversationStreamAPI.StreamError.server(status: -1, code: nil)
        }
        if http.statusCode == 200 { return }
        if http.statusCode == 404 { throw ConversationStreamAPI.StreamError.notEnabled }
        let code = errorCode(from: http)
        if code == "CHAT_STREAM_NOT_AVAILABLE" { throw ConversationStreamAPI.StreamError.notAvailable }
        throw ConversationStreamAPI.StreamError.server(status: http.statusCode, code: code)
    }

    private func errorCode(from http: HTTPURLResponse) -> String? {
        nil
    }
}

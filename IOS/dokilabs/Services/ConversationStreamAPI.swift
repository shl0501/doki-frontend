import Foundation

/// 대화 SSE 스트리밍. 답변이 다 만들어질 때까지 기다리지 않고, 문장이 확정될 때마다
/// 받아서 말풍선을 하나씩 붙인다.
///
/// 기존 `ConversationAPI.send()` 는 그대로 남는다. 이 엔드포인트는 chat-svc 에 콘텐츠가
/// 저작된 캐릭터에만 열리고(그 외에는 409), 서버 설정으로 꺼 둘 수도 있어서(404),
/// 두 경로 모두 살아 있어야 한다.
///
/// `EventSource` 를 못 쓴다 — 그건 GET 전용인데 발화는 POST 다. `URLSession.bytes(for:)`
/// 로 바이트를 직접 읽어 SSE 프레임을 만든다.
enum ConversationStreamAPI {

    /// 서버가 흘려보내는 한 조각.
    enum Event {
        /// 아직 확정되지 않은 초안. 화면에만 흐르고 저장되지 않는다.
        case draftDelta(String)
        /// 초안이 무효가 됐다. 지금까지 그린 초안을 지운다.
        case draftReset
        /// 문장 하나가 확정됐다. **말풍선은 여기서 붙인다.**
        case sentence(String)
        /// 이 턴이 끝났다. 세그먼트 전체가 들어 있다(재접속 시 이것만 올 수 있다).
        case outputReady(segments: [String])
        /// 생성 실패.
        case failed(code: String?)
    }

    enum StreamError: LocalizedError {
        /// 이 캐릭터는 스트리밍을 지원하지 않는다(chat-svc 위임 대상이 아님).
        case notAvailable
        /// 서버가 스트리밍을 꺼 뒀거나 라우트가 없다.
        case notEnabled
        case server(status: Int, code: String?)

        var errorDescription: String? {
            switch self {
            case .notAvailable, .notEnabled:
                return "이 캐릭터는 실시간 대화를 지원하지 않습니다."
            case .server(_, let code):
                return code ?? "대화 서버에 연결하지 못했습니다."
            }
        }

        /// 기존 방식으로 되돌아가도 되는 실패인가.
        var shouldFallBack: Bool {
            switch self {
            case .notAvailable, .notEnabled: return true
            case .server(let status, _): return status == 404 || status == 409
            }
        }
    }

    /// 한 턴을 보내고 서버가 흘려보내는 조각을 순서대로 받는다.
    ///
    /// `clientMessageID` 는 재시도해도 같은 값을 써야 한다 — 서버가 이 값으로 같은 턴을
    /// 알아보고 중복 생성을 막는다.
    static func send(
        characterRef: String,
        message: String,
        clientMessageID: String = UUID().uuidString,
        ttsClientID: String? = nil
    ) -> AsyncThrowingStream<Event, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let (bytes, response) = try await open(
                        characterRef: characterRef,
                        message: message,
                        clientMessageID: clientMessageID,
                        ttsClientID: ttsClientID
                    )
                    try check(response)
                    for try await event in frames(from: bytes) {
                        continuation.yield(event)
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

    // MARK: - 전송

    private static func open(
        characterRef: String,
        message: String,
        clientMessageID: String,
        ttsClientID: String?
    ) async throws -> (URLSession.AsyncBytes, URLResponse) {
        await GuestSession.ensure()

        let url = AppConfig.apiBaseURL
            .appending(path: "/api/v1/conversations/\(characterRef)/messages:stream")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        if let token = TokenStore.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        var body: [String: Any] = ["message": message, "client_message_id": clientMessageID]
        if let ttsClientID { body["tts_client_id"] = ttsClientID }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        // 스트림은 오래 열려 있다. 요청 타임아웃은 연결까지만 걸린다.
        request.timeoutInterval = 30

        return try await URLSession.shared.bytes(for: request)
    }

    private static func check(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else {
            throw StreamError.server(status: -1, code: nil)
        }
        switch http.statusCode {
        case 200: return
        case 404: throw StreamError.notEnabled
        case 409: throw StreamError.notAvailable
        default: throw StreamError.server(status: http.statusCode, code: nil)
        }
    }

    // MARK: - SSE 파싱

    /// 바이트를 프레임으로 자른다.
    ///
    /// **`bytes.lines` 를 쓸 수 없다.** `AsyncLineSequence` 는 빈 줄을 걸러 버리는데,
    /// SSE 에서 빈 줄이 곧 프레임 경계다. 그걸로 읽으면 프레임이 영영 확정되지 않아
    /// 스트림을 끝까지 소비하고도 이벤트가 하나도 안 나온다.
    ///
    /// 그래서 바이트를 직접 모아 `\n\n` 에서 끊는다. 경계까지 모인 뒤에 디코딩하므로
    /// 한글이 청크 경계에서 잘려도 깨지지 않는다.
    private static func frames(
        from bytes: URLSession.AsyncBytes
    ) -> AsyncThrowingStream<Event, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                var buffer = Data()
                do {
                    for try await byte in bytes {
                        buffer.append(byte)
                        while let range = buffer.firstRange(of: Data([0x0A, 0x0A])) {
                            let frame = buffer[buffer.startIndex..<range.lowerBound]
                            buffer.removeSubrange(buffer.startIndex..<range.upperBound)
                            if let text = String(data: frame, encoding: .utf8),
                               let event = parse(text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)) {
                                continuation.yield(event)
                            }
                        }
                    }
                    // 마지막 프레임이 빈 줄 없이 끝났으면 버린다. SSE 는 빈 줄에서만
                    // 프레임이 확정된다 — 잘린 조각을 그리면 반쪽 문장이 남는다.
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

    private static func parse(_ lines: [String]) -> Event? {
        var name: String?
        var dataLines: [String] = []
        for line in lines {
            if line.hasPrefix(":") { continue }   // 킵얼라이브 주석
            guard let colon = line.firstIndex(of: ":") else { continue }
            let field = String(line[line.startIndex..<colon])
            var value = String(line[line.index(after: colon)...])
            if value.hasPrefix(" ") { value.removeFirst() }
            switch field {
            case "event": name = value
            case "data": dataLines.append(value)
            default: break   // id 는 재접속용이라 이 화면에서는 안 쓴다
            }
        }
        guard let name else { return nil }

        let payload = json(dataLines.joined(separator: "\n"))
        switch name {
        case "draft_delta":
            guard let text = payload?["text"] as? String, !text.isEmpty else { return nil }
            return .draftDelta(text)
        case "draft_reset":
            return .draftReset
        case "sentence":
            guard let text = payload?["text"] as? String, !text.isEmpty else { return nil }
            return .sentence(text)
        case "output_ready":
            let segments = (payload?["segments"] as? [[String: Any]] ?? [])
                .compactMap { $0["text"] as? String }
                .filter { !$0.isEmpty }
            return .outputReady(segments: segments)
        case "failed":
            return .failed(code: payload?["errorCode"] as? String)
        default:
            // audio·video·accepted 는 이 화면이 쓰지 않는다.
            return nil
        }
    }

    private static func json(_ text: String) -> [String: Any]? {
        guard let data = text.data(using: .utf8) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }
}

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
        /// 지금은 받아 줄 수 없지만 잠시 뒤 같은 요청이 통한다. `after` 는 서버가 준 대기 초.
        case busy(code: String, after: TimeInterval)
        case server(status: Int, code: String?)

        var errorDescription: String? {
            switch self {
            case .notAvailable, .notEnabled:
                return "이 캐릭터는 실시간 대화를 지원하지 않습니다."
            case .busy:
                return "잠시 뒤 다시 시도해 주세요."
            case .server(_, let code):
                return code ?? "대화 서버에 연결하지 못했습니다."
            }
        }

        /// 기존 방식으로 되돌아가도 되는 실패인가.
        var shouldFallBack: Bool {
            switch self {
            case .notAvailable, .notEnabled: return true
            case .busy: return false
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
                    try await check(response, bytes: bytes)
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

    /// 세션을 여는 캐릭터의 첫 마디를 받는다. 유저 발화 없이 turn 0 을 만든다.
    ///
    /// 유저 입력을 활성화하기 전에 부른다. 이미 만들어진 방이면 같은 endpoint 가 저장된
    /// 첫 마디를 그대로 재생하므로, 앱을 다시 켜도 화면이 같다.
    ///
    /// 404 `notEnabled` 는 서버가 이 기능을 꺼 둔 상태다 — 호출자는 기존 고정 인사말로
    /// 되돌아가야 한다. 409 `notAvailable` 은 이미 대화가 시작된 방이라 첫 마디를 넣을
    /// 자리가 없다는 뜻이고, 이때도 조용히 넘어간다.
    static func opening(
        characterRef: String,
        ttsClientID: String? = nil
    ) -> AsyncThrowingStream<Event, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let (bytes, response) = try await open(
                        characterRef: characterRef,
                        message: nil,
                        clientMessageID: nil,
                        ttsClientID: ttsClientID
                    )
                    try await check(response, bytes: bytes)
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
        message: String?,
        clientMessageID: String?,
        ttsClientID: String?
    ) async throws -> (URLSession.AsyncBytes, URLResponse) {
        await GuestSession.ensure()

        // 발화가 없으면 오프닝 경로다. 두 endpoint 는 같은 SSE 프레임을 쓴다.
        let path = message == nil
            ? "/api/v1/conversations/\(characterRef)/opening:stream"
            : "/api/v1/conversations/\(characterRef)/messages:stream"
        let url = AppConfig.apiBaseURL
            .appending(path: path)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        if let token = TokenStore.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        // 오프닝은 유저 발화가 없어 턴 식별자도 없다. 서버 스키마가 추가 필드를 거부한다.
        var body: [String: Any] = [:]
        if let clientMessageID { body["client_message_id"] = clientMessageID }
        if let message { body["message"] = message }
        if let ttsClientID { body["tts_client_id"] = ttsClientID }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        // 스트림은 오래 열려 있다. 요청 타임아웃은 연결까지만 걸린다.
        request.timeoutInterval = 30

        return try await URLSession.shared.bytes(for: request)
    }

    /// 409 는 두 가지다 — 이 방에서 영영 안 되는 것과, 잠시 뒤면 되는 것.
    ///
    /// 관계 평가가 밀리면 서버가 `ASSESSMENT_BACKLOG` 로 새 턴을 잠시 막는다. 이건 실패가
    /// 아니라 "지금은 말고"라서, 기존 방식으로 내려가면 안 된다 — 같은 발화를 다른 경로로
    /// 두 번 보내게 된다. 몸통의 code 를 봐야 둘을 가른다.
    private static func check(
        _ response: URLResponse,
        bytes: URLSession.AsyncBytes
    ) async throws {
        guard let http = response as? HTTPURLResponse else {
            throw StreamError.server(status: -1, code: nil)
        }
        switch http.statusCode {
        case 200: return
        case 404: throw StreamError.notEnabled
        case 409:
            let code = await errorCode(from: bytes)
            if code == "ASSESSMENT_BACKLOG" || code == "GENERATION_IN_PROGRESS" {
                throw StreamError.busy(code: code ?? "", after: retryAfter(http))
            }
            throw StreamError.notAvailable
        case 429, 503:
            throw StreamError.busy(
                code: await errorCode(from: bytes) ?? "", after: retryAfter(http)
            )
        default: throw StreamError.server(status: http.statusCode, code: nil)
        }
    }

    /// 오류 몸통의 `detail.error.code`. 스트림이 아니라 JSON 한 덩이로 온다.
    private static func errorCode(from bytes: URLSession.AsyncBytes) async -> String? {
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
        guard
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        let detail = root["detail"] as? [String: Any]
        let error = detail?["error"] as? [String: Any]
        return error?["code"] as? String ?? detail?["code"] as? String
    }

    /// 서버가 준 `Retry-After`. 없거나 이상하면 1초로 본다.
    private static func retryAfter(_ http: HTTPURLResponse) -> TimeInterval {
        let raw = http.value(forHTTPHeaderField: "Retry-After")
        let parsed = raw.flatMap(TimeInterval.init) ?? 1
        return min(max(parsed, 0.5), 5)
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

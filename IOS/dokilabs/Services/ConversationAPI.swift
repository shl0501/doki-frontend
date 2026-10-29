import Foundation

/// 캐릭터가 채팅에 보낸 사진. 대화 이력의 사진 행에 실려 온다.
///
/// locked 면 크레딧을 써야 원본을 볼 수 있다. url 은 잠금과 무관하게 항상 오므로
/// 잠긴 사진은 화면에서 가려서(블러) 그려야 한다.
struct ChatPhoto: Decodable, Equatable {
    let messageId: Int
    let photoId: Int
    let url: String?
    let title: String?
    let locked: Bool
    let unlockCost: Int?

    var imageURL: URL? { url.flatMap(URL.init(string:)) }
    /// 잠긴 사진은 서버가 앱에 주소를 주지 않는다(api-svc #77, `url: null`).
    /// 그런 사진은 채팅에 아예 그리지 않는다 — Android StorePolicy 의 잠긴 사진 숨김과 같다.
    var isHiddenLocked: Bool { locked && imageURL == nil }

    enum CodingKeys: String, CodingKey {
        case url, title, locked
        case messageId = "message_id"
        case photoId = "photo_id"
        case unlockCost = "unlock_cost"
    }
}

/// 대화 목록 한 줄. 백엔드 GET /api/v1/conversations.
struct ConversationRow: Decodable, Identifiable, Equatable {
    let characterId: Int
    let characterName: String?
    let handle: String?
    let preview: String?
    let lastMessageAt: Date?
    let urgent: Bool
    let profilePhotoURL: String?
    /// 이 회원과 이 캐릭터의 관계 단계(0..3). 서버가 유일한 출처다.
    let stage: Int
    /// 아직 열려 있는 통화(나갔다 돌아올 수 있는 판). 없으면 nil.
    let activeCall: ActiveCallSummary?

    var id: Int { characterId }
    var photoURL: URL? { profilePhotoURL.flatMap(URL.init(string:)) }

    enum CodingKeys: String, CodingKey {
        case handle, preview, urgent, stage
        case characterId = "character_id"
        case characterName = "character_name"
        case lastMessageAt = "last_message_at"
        case profilePhotoURL = "profile_photo_url"
        case activeCall = "active_call"
    }
}

/// 대화 목록 줄에 실린 열린 통화. 스테이지 화면이 "이어서 하기"를 띄울지 이걸로 시작한다.
struct ActiveCallSummary: Decodable, Equatable {
    let callID: Int
    let missionStage: Int?

    enum CodingKeys: String, CodingKey {
        case callID = "call_id"
        case missionStage = "mission_stage"
    }
}

struct ConversationListResponse: Decodable {
    let conversations: [ConversationRow]
}

struct ConversationPreferences: Decodable {
    let isPinned: Bool
    let notificationsMuted: Bool

    enum CodingKeys: String, CodingKey {
        case isPinned = "is_pinned"
        case notificationsMuted = "notifications_muted"
    }
}

/// 대화 이력 한 건. role 은 보낸 주체(member/character).
struct ConversationMessage: Decodable, Identifiable, Equatable {
    let id: Int
    let role: String?
    let messageType: String?
    let content: String?
    let callId: Int?
    let createdAt: Date?
    /// message_type == "photo" 인 행에만 채워진다.
    let photo: ChatPhoto?

    var isFromMe: Bool { role == "member" || role == "user" }

    enum CodingKeys: String, CodingKey {
        case id, role, content, photo
        case messageType = "message_type"
        case callId = "call_id"
        case createdAt = "created_at"
    }
}

struct ConversationMessagesResponse: Decodable {
    let messages: [ConversationMessage]
    let nextCursor: String?

    enum CodingKeys: String, CodingKey {
        case messages
        case nextCursor = "next_cursor"
    }
}

enum ConversationAPIError: LocalizedError {
    case server(message: String)

    var errorDescription: String? {
        switch self {
        case .server(let message): return message
        }
    }
}

enum ConversationAPI {
    /// GET /api/v1/conversations — 내 대화 목록. 인증 필수(토큰 없으면 401).
    static func list() async throws -> [ConversationRow] {
        let data = try await get(path: "/api/v1/conversations")
        return try decoder().decode(ConversationListResponse.self, from: data).conversations
    }

    static func preferences(characterID: Int) async throws -> ConversationPreferences {
        let data = try await get(path: "/api/v1/conversations/\(characterID)/preferences")
        return try decoder().decode(ConversationPreferences.self, from: data)
    }

    static func updatePreferences(
        characterID: Int,
        isPinned: Bool? = nil,
        notificationsMuted: Bool? = nil
    ) async throws -> ConversationPreferences {
        var body: [String: Bool] = [:]
        if let isPinned { body["is_pinned"] = isPinned }
        if let notificationsMuted { body["notifications_muted"] = notificationsMuted }
        let data = try await mutate(
            path: "/api/v1/conversations/\(characterID)/preferences",
            method: "PATCH",
            body: try JSONSerialization.data(withJSONObject: body)
        )
        return try decoder().decode(ConversationPreferences.self, from: data)
    }

    static func leave(characterID: Int) async throws {
        _ = try await mutate(path: "/api/v1/conversations/\(characterID)/leave", method: "POST")
    }

    /// GET /api/v1/conversations/{id}/messages — 화면이 그리는 순서(오래된 것부터)로 맞춰 준다.
    ///
    /// **예전에는 무조건 뒤집었다.** 서버가 최신순으로 준다고 보고 `reversed()` 를 걸어
    /// 뒀는데 실제 응답은 오래된 순이라, 대화방을 다시 열면 이력이 거꾸로 쌓여 있었다.
    /// 순서를 서버 응답 순서에 맡기지 않고 시각으로 정렬한다 — 어느 쪽으로 내려오든
    /// 화면은 같게 나온다. 시각이 비면(구버전 응답) 받은 순서를 그대로 둔다.
    static func messages(characterID: Int, limit: Int = 30) async throws -> [ConversationMessage] {
        let data = try await get(
            path: "/api/v1/conversations/\(characterID)/messages",
            query: [URLQueryItem(name: "limit", value: String(limit))]
        )
        let rows = try decoder().decode(ConversationMessagesResponse.self, from: data).messages
        guard rows.allSatisfy({ $0.createdAt != nil }) else { return rows }
        return rows.sorted { lhs, rhs in
            guard let l = lhs.createdAt, let r = rhs.createdAt else { return false }
            // 같은 초에 여러 건이 들어오면 id 로 가른다(서버가 순번을 보장한다).
            return l == r ? lhs.id < rhs.id : l < r
        }
    }

    private static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .flexibleISO8601
        return decoder
    }

    /// 인증이 필요한 GET. 토큰이 없으면 먼저 게스트 세션을 받고, 401 이면 한 번 재발급 후 재시도한다.
    private static func get(path: String, query: [URLQueryItem] = []) async throws -> Data {
        await GuestSession.ensure()

        let (data, status, requestToken) = try await rawGet(path: path, query: query)
        if (200..<300).contains(status) { return data }

        if status == 401 {
            // 토큰이 만료됐거나 저장이 유실된 경우 — 새로 받고 한 번만 다시 시도한다.
            await GuestSession.refresh(ifCurrentTokenIs: requestToken)
            let (retryData, retryStatus, _) = try await rawGet(path: path, query: query)
            if (200..<300).contains(retryStatus) { return retryData }
            throw ConversationAPIError.server(
                message: serverMessage(from: retryData, statusCode: retryStatus)
            )
        }
        throw ConversationAPIError.server(message: serverMessage(from: data, statusCode: status))
    }

    private static func rawGet(
        path: String, query: [URLQueryItem]
    ) async throws -> (Data, Int, String?) {
        var url = AppConfig.apiBaseURL.appending(path: path)
        if !query.isEmpty {
            url.append(queryItems: query)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 15
        let requestToken = TokenStore.accessToken
        if let token = requestToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            return (data, (response as? HTTPURLResponse)?.statusCode ?? -1, requestToken)
        } catch let error as URLError {
            throw ConversationAPIError.server(message: networkMessage(for: error))
        }
    }

    private static func mutate(path: String, method: String, body: Data? = nil) async throws -> Data {
        await GuestSession.ensure()
        func send() async throws -> (Data, Int, String?) {
            var request = URLRequest(url: AppConfig.apiBaseURL.appending(path: path))
            request.httpMethod = method
            request.httpBody = body
            request.timeoutInterval = 15
            if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
            let token = TokenStore.accessToken
            if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                return (data, (response as? HTTPURLResponse)?.statusCode ?? -1, token)
            } catch let error as URLError {
                throw ConversationAPIError.server(message: networkMessage(for: error))
            }
        }
        var (data, status, token) = try await send()
        if status == 401 {
            await GuestSession.refresh(ifCurrentTokenIs: token)
            (data, status, token) = try await send()
        }
        guard (200..<300).contains(status) else {
            throw ConversationAPIError.server(message: serverMessage(from: data, statusCode: status))
        }
        return data
    }

    private static func serverMessage(from data: Data, statusCode: Int) -> String {
        struct Body: Decodable { let detail: String? }
        if let detail = (try? JSONDecoder().decode(Body.self, from: data))?.detail,
           !detail.isEmpty {
            return detail
        }
        switch statusCode {
        case 401: return LocaleStore.text("로그인이 필요합니다.")
        case 404: return LocaleStore.text("캐릭터를 찾을 수 없습니다.")
        case 422: return LocaleStore.text("메시지 형식이 올바르지 않습니다.")
        case 502: return LocaleStore.text("캐릭터 응답 생성에 실패했습니다. 잠시 후 다시 시도해 주세요.")
        default: return LocaleStore.text("메시지 전송에 실패했습니다.")
        }
    }

    private static func networkMessage(for error: URLError) -> String {
        switch error.code {
        case .cannotFindHost, .dnsLookupFailed:
            return LocaleStore.text("서버 주소를 찾을 수 없습니다. API 주소를 확인해 주세요.")
        case .cannotConnectToHost, .networkConnectionLost, .notConnectedToInternet:
            return LocaleStore.text("서버에 연결할 수 없습니다. 백엔드가 실행 중인지 확인해 주세요.")
        case .timedOut:
            return LocaleStore.text("서버 응답이 지연되고 있습니다. 잠시 후 다시 시도해 주세요.")
        default:
            return LocaleStore.text("네트워크 오류로 요청에 실패했습니다.")
        }
    }
}

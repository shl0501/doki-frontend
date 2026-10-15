import Foundation

/// 통화 한 판을 서버에 기록한다. 통화가 곧 미션이라, 이 기록이 관계 진행 이력이다(ADR-0015).
///
/// 시작할 때 서버가 "이번 판이 몇 단계에 도전하는지"를 박아 두고, 끝낼 때 성패를 받아
/// 성공이면 그 단계까지 관계를 올린다. 올리는 건 서버가 하고, 앱은 결과를 받아 쓰기만 한다.
/// 통화를 열지 못한 이유 중, 앱이 **다르게 대응해야 하는** 것.
enum CallSessionError: LocalizedError {
    /// 게스트 체험 분량을 다 썼다. 가입하면 이어서 할 수 있다.
    case guestLimitReached(limit: Int)
    /// 서버가 거절한 이유. 통화 시작 화면이 원인을 숨기지 않고 그대로 알려 준다.
    case server(message: String)

    var errorDescription: String? {
        switch self {
        case .guestLimitReached:
            return nil
        case .server(let message):
            return message
        }
    }
}

enum CallSessionAPI {
    struct Session: Decodable {
        let callID: Int
        let missionStage: Int?

        enum CodingKeys: String, CodingKey {
            case callID = "call_id"
            case missionStage = "mission_stage"
        }
    }

    struct Outcome: Decodable {
        let missionStage: Int?
        let missionCleared: Bool?
        /// 종료 후 이 캐릭터와의 현재 단계(0..3).
        let stage: Int?
        /// 판정을 보여 줄 결말 영상. 도전한 단계의 성공본·실패본 중 결과에 맞는 쪽이다.
        /// 아직 안 올린 단계면 nil 이고, 그러면 앱은 번들의 기본 영상으로 떨어진다.
        let resultVideoURL: String?
        /// 정산이 만든 캐릭터의 마지막 대사(수락·거절). 결말 화면에 띄운다.
        let finalDialogue: String?
        /// 왜 그렇게 판정됐는지. 실패 안내에 쓸 수 있다.
        let reasonCodes: [String]

        enum CodingKeys: String, CodingKey {
            case missionStage = "mission_stage"
            case missionCleared = "mission_cleared"
            case stage
            case resultVideoURL = "result_video_url"
            case finalDialogue = "final_dialogue"
            case reasonCodes = "reason_codes"
        }
    }

    static func start(characterID: Int, transport: URLSession = .shared) async throws -> Session {
        await GuestSession.ensure()
        let owner = TokenStore.sessionGeneration
        try await LocaleStore.prepareForNewCall(transport: transport)
        guard owner == TokenStore.sessionGeneration else { throw URLError(.cancelled) }
        return try await post(path: "/api/v1/conversations/\(characterID)/calls", body: [:], as: Session.self, transport: transport)
    }

    /// 통화를 끝내고 미션 성패를 알린다.
    ///
    /// 성패 판정을 아직 서버가 하지 않아 앱이 알려 준다. 서버 판정 규칙이 정해지면
    /// 이 인자는 무시되고 서버가 정한다.
    static func end(callID: Int, missionCleared: Bool) async throws -> Outcome {
        try await post(
            path: "/api/v1/calls/\(callID)/end",
            body: ["mission_cleared": missionCleared],
            as: Outcome.self
        )
    }

    struct Reaction: Decodable {
        let dialogue: String
        let asideToken: String
        /// 스테이지 통화에서 남은 먼저 반응 수. 여자친구 통화는 nil.
        let remaining: Int?

        enum CodingKeys: String, CodingKey {
            case dialogue
            case asideToken = "aside_token"
            case remaining
        }
    }

    /// 사용자 행동을 보고 캐릭터가 먼저 한마디 건넨다. 턴을 쓰지 않는다.
    /// 거절(간격·횟수·진행 중 턴·꺼짐)이나 실패는 nil — 사용자에게 보이지 않는다.
    static func reaction(callID: Int, observation: ObservationPayload, ttsClientID: String?) async -> Reaction? {
        guard let observationObject = observation.jsonObject else { return nil }
        var body: [String: Any] = ["observation": observationObject]
        if let ttsClientID { body["tts_client_id"] = ttsClientID }
        return try? await post(path: "/api/v1/calls/\(callID)/reaction", body: body, as: Reaction.self)
    }

    /// 통화 도중 나갔다. 판정 없이 판만 닫는다.
    ///
    /// `end` 와 나뉘는 이유는 결과다. 나간 판을 정산하면 나눈 이야기가 모자라
    /// 언제나 실패가 되는데, 앱은 "이번 도전은 여기서 끝난다"고만 알렸지
    /// "졌다"고는 하지 않았다.
    ///
    /// 실패해도 알리지 않는다 — 사용자는 이미 나가는 중이고, 여기서 오류를 띄우면
    /// 나가지도 못한 채 붙잡히는 꼴이 된다.
    static func abandon(callID: Int) async {
        await GuestSession.ensure()

        var request = URLRequest(
            url: AppConfig.apiBaseURL.appending(path: "/api/v1/calls/\(callID)/abandon")
        )
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token = TokenStore.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        _ = try? await URLSession.shared.data(for: request)
    }

    private static func post<T: Decodable>(
        path: String, body: [String: Any], as type: T.Type, transport: URLSession = .shared
    ) async throws -> T {
        await GuestSession.ensure()

        let encodedBody = try JSONSerialization.data(withJSONObject: body)
        var (data, statusCode, requestToken) = try await rawPost(path: path, body: encodedBody, transport: transport)

        // 다른 API 는 이미 만료 토큰을 한 번 갱신해 재시도한다. 통화 시작만 이 처리가
        // 빠져 있어, 앱을 오래 켜 둔 시뮬레이터에서는 서버가 정상이어도 매번 401 뒤
        // "통화를 시작하지 못했어요"만 떴다.
        if statusCode == 401 {
            guard requestToken == TokenStore.accessToken else { throw URLError(.cancelled) }
            await GuestSession.refresh(ifCurrentTokenIs: requestToken)
            if path.hasSuffix("/calls") { try await LocaleStore.prepareForNewCall(transport: transport) }
            (data, statusCode, requestToken) = try await rawPost(path: path, body: encodedBody, transport: transport)
        }

        // 게스트가 체험 분량을 다 썼다. 다른 실패와 섞으면 "통화가 안 된다"로 보이고,
        // 정작 가입하면 된다는 것을 알릴 수 없다.
        if statusCode == 403,
           let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let detail = body["detail"] as? [String: Any],
           (detail["code"] as? String) == "GUEST_CALL_LIMIT_REACHED" {
            throw CallSessionError.guestLimitReached(limit: detail["limit"] as? Int ?? 3)
        }
        guard (200..<300).contains(statusCode) else {
            throw CallSessionError.server(message: serverMessage(from: data, statusCode: statusCode))
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    private static func rawPost(path: String, body: Data, transport: URLSession) async throws -> (Data, Int, String?) {
        var request = URLRequest(url: AppConfig.apiBaseURL.appending(path: path))
        request.httpMethod = "POST"
        // 통화 종료는 chat-svc 정산(4축 평가)을 동기로 기다린다. 실측 15.7초가 나와
        // 15초 타임아웃에 매번 걸렸고, 그때마다 `catch` 로 빠져 판정도 결말 영상 URL 도
        // 못 받았다 — 캐릭터마다 다른 영상이 있는데 번들 기본본만 떴다.
        //
        // 서버의 `CHAT_SVC_TURN_TIMEOUT_SECONDS` 가 45초라 그보다 넉넉히 잡는다.
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let requestToken = TokenStore.accessToken
        if let token = requestToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = body

        let (data, response) = try await transport.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        AuthLog.info("Call session POST | path=\(path) status=\(http.statusCode)")
        return (data, http.statusCode, requestToken)
    }

    private static func serverMessage(from data: Data, statusCode: Int) -> String {
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let detail = object["detail"] as? String,
           !detail.isEmpty {
            return detail
        }
        switch statusCode {
        case 401:
            return LocaleStore.text("로그인 세션이 만료됐어요. 앱을 다시 열어 주세요.")
        case 404:
            return LocaleStore.text("캐릭터를 찾을 수 없어요.")
        case 409:
            return LocaleStore.text("아직 통화를 준비 중인 캐릭터예요.")
        default:
            return LocaleStore.text("통화 서버 오류({n})가 발생했어요.").replacingOccurrences(of: "{n}", with: "\(statusCode)")
        }
    }
}

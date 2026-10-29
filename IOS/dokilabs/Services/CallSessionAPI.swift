import Foundation

/// 통화 한 판을 서버에 기록한다. 통화가 곧 미션이라, 이 기록이 관계 진행 이력이다(ADR-0015).
///
/// 시작할 때 서버가 "이번 판이 몇 단계에 도전하는지"를 박아 두고, 끝낼 때 성패를 받아
/// 성공이면 그 단계까지 관계를 올린다. 올리는 건 서버가 하고, 앱은 결과를 받아 쓰기만 한다.
/// 통화를 열지 못한 이유 중, 앱이 **다르게 대응해야 하는** 것.
enum CallSessionError: LocalizedError {
    /// 게스트 체험 분량을 다 썼다. 가입하면 이어서 할 수 있다.
    case guestLimitReached(limit: Int)
    /// 크레딧이 모자라 서버가 통화를 열지 않았다(402). 충전하면 된다.
    case insufficientCredit(InsufficientCreditError)
    /// 이 캐릭터에게 계정 언어(`locale`)의 목소리가 없다(409 `VOICE_LANGUAGE_NOT_AVAILABLE`).
    /// 다시 시도해도 같다 — `available` 중 하나로 언어를 바꿔야 통화가 열린다.
    case voiceLanguageUnavailable(locale: String, available: [String])
    /// 서버가 거절한 이유. 통화 시작 화면이 원인을 숨기지 않고 그대로 알려 준다.
    case server(message: String)

    var errorDescription: String? {
        switch self {
        case .guestLimitReached:
            return nil
        case .server(let message):
            return message
        case .insufficientCredit(let shortage):
            return shortage.errorDescription
        case .voiceLanguageUnavailable:
            return LocaleStore.text("이 언어로는 아직 통화할 수 없어요")
        }
    }
}

enum CallSessionAPI {
    struct Session: Decodable {
        let callID: Int
        let missionStage: Int?
        /// 나갔던 판으로 돌아왔고 그 판에 내 발화가 있다(이어하기). 첫 마디를 다시 청하지 않고
        /// `detail` 의 전사를 깐 뒤 입력부터 잇는다. 첫 마디만 듣고 나간 판은 false 다.
        let resumed: Bool?
        /// 여자친구 통화의 이용권(첫 1분은 시작할 때 냈다). 과금이 없는 통화는 nil.
        let billing: CallBilling?

        enum CodingKeys: String, CodingKey {
            case callID = "call_id"
            case missionStage = "mission_stage"
            case resumed
            case billing
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            callID = try c.decode(Int.self, forKey: .callID)
            missionStage = try c.decodeIfPresent(Int.self, forKey: .missionStage)
            resumed = try c.decodeIfPresent(Bool.self, forKey: .resumed)
            // 이용권 블록이 어긋나도 통화는 연다 — 다음 턴에서 서버가 다시 확인한다.
            billing = (try? c.decodeIfPresent(CallBilling.self, forKey: .billing)) ?? nil
        }
    }

    /// `GET /calls/{id}`. 통화에 묶인 chat-svc run 의 지금 모습. 못 읽으면 session 이 nil.
    struct Detail: Decodable {
        let callID: Int
        let status: String?
        let missionStage: Int?
        let session: RunSession?

        enum CodingKeys: String, CodingKey {
            case callID = "call_id"
            case status
            case missionStage = "mission_stage"
            case session
        }
    }

    struct RunSession: Decodable {
        /// chat-svc 원문. ACTIVE | RESOLVING | COMPLETED | ABANDONED
        let runStatus: String
        let turnsUsed: Int?
        /// 0 이면 발화는 못 받고 고백(정산)만 남았다.
        let turnsRemaining: Int?
        let turnLimit: Int?
        let messages: [RunMessage]
        /// 이 판의 호감도. 공략도가 없는 판은 nil.
        let affinity: RunAffinity?

        enum CodingKeys: String, CodingKey {
            case runStatus = "run_status"
            case turnsUsed = "turns_used"
            case turnsRemaining = "turns_remaining"
            case turnLimit = "turn_limit"
            case messages, affinity
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            runStatus = try c.decode(String.self, forKey: .runStatus)
            turnsUsed = try c.decodeIfPresent(Int.self, forKey: .turnsUsed)
            turnsRemaining = try c.decodeIfPresent(Int.self, forKey: .turnsRemaining)
            turnLimit = try c.decodeIfPresent(Int.self, forKey: .turnLimit)
            messages = try c.decodeIfPresent([RunMessage].self, forKey: .messages) ?? []
            // 호감도 블록이 어긋나도 전사는 살린다 — 게이지만 비어 시작한다.
            affinity = try? c.decodeIfPresent(RunAffinity.self, forKey: .affinity)
        }
    }

    /// 전사 한 줄. turn 0 은 캐릭터 첫 마디다.
    struct RunMessage: Decodable {
        let turnNo: Int
        let role: String
        let text: String

        enum CodingKeys: String, CodingKey {
            case turnNo = "turn_no"
            case role, text
        }
    }

    struct RunAffinity: Decodable {
        let score: Int
        let target: Int
        let lastTurnNo: Int?
        let lastTurnTotal: Int?
        let topCategory: String?

        enum CodingKeys: String, CodingKey {
            case score, target
            case lastTurnNo = "last_turn_no"
            case lastTurnTotal = "last_turn_total"
            case topCategory = "top_category"
        }

        /// 턴 스트림 `assessment_ready` 가 주는 모양으로. 게이지가 둘을 같은 값으로 그린다.
        var streamAffinity: ConversationStreamEvent.AssessmentReady.Affinity {
            .init(
                score: score,
                target: target,
                rulesVersion: nil,
                lastTurn: lastTurnNo.map {
                    .init(turnNo: $0, turnTotal: lastTurnTotal ?? 0, topCategory: topCategory)
                }
            )
        }
    }

    /// 열린 판이 이어서 할 수 있는가. 내 발화가 한 번이라도 있고 run 이 살아 있어야 한다 —
    /// 서버가 `resumed` 를 돌려주는 조건과 같다. 첫 마디만 듣고 나간 판은 새로 하는 것과 같다.
    static func isResumable(_ session: RunSession?) -> Bool {
        guard let session, (session.turnsUsed ?? 0) > 0 else { return false }
        return session.runStatus == "ACTIVE" || session.runStatus == "RESOLVING"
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

    /// GET /api/v1/calls/{id} — 이어하기 재진입과 스테이지 화면의 "이어서 하기"가 읽는다.
    static func detail(callID: Int, transport: URLSession = .shared) async throws -> Detail {
        await GuestSession.ensure()
        var (data, status, requestToken) = try await rawGet(path: "/api/v1/calls/\(callID)", transport: transport)
        if status == 401 {
            guard requestToken == TokenStore.accessToken else { throw URLError(.cancelled) }
            await GuestSession.refresh(ifCurrentTokenIs: requestToken)
            (data, status, _) = try await rawGet(path: "/api/v1/calls/\(callID)", transport: transport)
        }
        guard (200..<300).contains(status) else {
            throw CallSessionError.server(message: serverMessage(from: data, statusCode: status))
        }
        return try JSONDecoder().decode(Detail.self, from: data)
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
    /// 크레딧 부족(402)만은 던진다 — 여자친구 통화가 그 자리에서 소진 상태로 넘어가야 한다.
    static func reaction(callID: Int, observation: ObservationPayload, ttsClientID: String?) async throws -> Reaction? {
        guard let observationObject = observation.jsonObject else { return nil }
        var body: [String: Any] = ["observation": observationObject]
        if let ttsClientID { body["tts_client_id"] = ttsClientID }
        do {
            return try await post(path: "/api/v1/calls/\(callID)/reaction", body: body, as: Reaction.self)
        } catch CallSessionError.insufficientCredit(let shortage) {
            throw shortage
        } catch {
            return nil
        }
    }

    /// `POST /calls/{id}/tick` — 여자친구 통화의 다음 1분을 산다(이미 낸 시간 안이면 그대로 통과).
    ///
    /// 여자친구 통화가 아니거나 가격이 0 이면 서버가 `per_minute: 0` 을 준다.
    static func tick(callID: Int, transport: URLSession = .shared) async -> CallTickResult {
        struct Body: Decodable {
            let billing: CallBilling
            let creditBalance: Int?

            enum CodingKeys: String, CodingKey { case creditBalance = "credit_balance" }

            init(from decoder: Decoder) throws {
                billing = try CallBilling(from: decoder)
                let c = try decoder.container(keyedBy: CodingKeys.self)
                creditBalance = try? c.decodeIfPresent(Int.self, forKey: .creditBalance)
            }
        }
        do {
            let body = try await post(path: "/api/v1/calls/\(callID)/tick", body: [:], as: Body.self, transport: transport)
            return .billed(body.billing, creditBalance: body.creditBalance)
        } catch CallSessionError.insufficientCredit(let shortage) {
            return .insufficient(shortage)
        } catch {
            return .failed
        }
    }

    /// 판정 없이 판만 닫는다. 여자친구 자유 통화를 끊을 때와 "처음부터 다시"가 쓴다.
    ///
    /// `end` 와 나뉘는 이유는 결과다. 닫는 판을 정산하면 나눈 이야기가 모자라
    /// 언제나 실패가 된다.
    ///
    /// 닫혔으면 true. "처음부터 다시"는 이걸 기다린다 — 닫히기 전에 새로 걸면 서버가
    /// 같은 판을 돌려줘 또 이어진다. 나가는 길에서는 기다리지 않고 결과도 버린다.
    @discardableResult
    static func abandon(callID: Int) async -> Bool {
        await simplePost(path: "/api/v1/calls/\(callID)/abandon")
    }

    /// 통화 화면을 떠난다. **판은 닫지 않는다**(api-svc `POST /calls/{id}/leave`).
    ///
    /// 서버는 통화를 active 로, run 을 열린 채로 두고 타임라인에 이탈만 남긴다. 다음
    /// `start` 가 같은 판으로 돌아와 남은 턴과 호감도를 잇는다(이어하기). 멱등이라 유실돼도
    /// 다음 진입은 어차피 같은 판이다 — 응답을 기다리지 않는다.
    static func leave(callID: Int) async {
        await simplePost(path: "/api/v1/calls/\(callID)/leave")
    }

    /// 본문 없는 POST. 실패는 false 로만 알린다 — 오류를 띄울 자리가 아닌 호출들이다.
    private static func simplePost(path: String) async -> Bool {
        await GuestSession.ensure()

        var request = URLRequest(url: AppConfig.apiBaseURL.appending(path: path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token = TokenStore.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = Data("{}".utf8)
        guard let (_, response) = try? await URLSession.shared.data(for: request),
              let status = (response as? HTTPURLResponse)?.statusCode else { return false }
        return (200..<300).contains(status)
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
        if let shortage = InsufficientCreditError.parse(status: statusCode, data: data) {
            throw CallSessionError.insufficientCredit(shortage)
        }
        // 캐릭터에 그 언어 목소리가 없다. 일반 409("준비 중")로 읽으면 다시 시도만 권하게 된다.
        if let voice = voiceLanguageUnavailable(status: statusCode, data: data) {
            throw voice
        }
        guard (200..<300).contains(statusCode) else {
            throw CallSessionError.server(message: serverMessage(from: data, statusCode: statusCode))
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    /// 서버가 캐릭터에 그 언어 목소리가 없을 때 주는 코드(api-svc `voice_lookup.ERROR_CODE`).
    static let voiceLanguageCode = "VOICE_LANGUAGE_NOT_AVAILABLE"

    /// `409 {"detail":{"code":"VOICE_LANGUAGE_NOT_AVAILABLE","locale":"hi","available":["ko"]}}` 를 읽는다.
    static func voiceLanguageUnavailable(status: Int, data: Data) -> CallSessionError? {
        guard status == 409,
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let detail = root["detail"] as? [String: Any],
              (detail["code"] as? String) == voiceLanguageCode else { return nil }
        let available = (detail["available"] as? [Any] ?? [])
            .compactMap { ($0 as? String)?.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return .voiceLanguageUnavailable(locale: detail["locale"] as? String ?? "", available: available)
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

    private static func rawGet(path: String, transport: URLSession) async throws -> (Data, Int, String?) {
        var request = URLRequest(url: AppConfig.apiBaseURL.appending(path: path))
        request.httpMethod = "GET"
        request.timeoutInterval = 15
        let requestToken = TokenStore.accessToken
        if let token = requestToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await transport.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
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

/// 통화 목소리 언어 안내가 쓰는 표. 서버 콘텐츠 언어 코드 → (앱 언어 코드, 그 언어로 쓴 이름).
enum CallVoiceLanguage {
    static let ui: [String: (appLocale: String, name: String)] = [
        "ko": ("ko-KR", "한국어"),
        "en": ("en-US", "English"),
        "ja": ("ja-JP", "日本語"),
        "hi": ("hi-IN", "हिन्दी"),
        "es": ("es-ES", "Español"),
    ]

    /// 바꿔 걸 언어. 한국어가 있으면 먼저 권한다(모든 캐릭터의 기본 언어), 없으면 앱이 아는 첫 언어.
    static func suggestion(from available: [String]) -> (appLocale: String, name: String)? {
        let codes = available.map { $0.lowercased() }
        if codes.contains("ko"), let ko = ui["ko"] { return ko }
        return codes.lazy.compactMap { ui[$0] }.first
    }

    /// 통화 화면에 들어가기 전에 막을지(2026-10-29, 웹 `callLanguageBlockOf` 와 같은 규칙).
    ///
    /// 프로필의 `call_locales` 에 지금 화면 언어의 콘텐츠 코드(앞 두 글자, es-ES → es)가 없으면 서버가
    /// 통화 시작을 409 로 거절한다 — 연결 화면을 열기 전에 같은 안내를 띄운다. 빈 목록은 어느 언어로도
    /// 못 건다는 뜻이라 막는다. 목록이 없으면(구버전 서버·언어로 막지 않는 캐릭터) nil.
    static func block(callLocales: [String]?, appLocale: String = LocaleStore.preferred) -> CallLanguageBlock? {
        guard let callLocales else { return nil }
        let wanted = String(appLocale.prefix(2)).lowercased()
        let available = callLocales
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if available.contains(where: { $0.lowercased() == wanted }) { return nil }
        return CallLanguageBlock(locale: wanted, available: available)
    }

    /// 앱·계정 언어를 바꾼다. 설정 화면의 언어 선택과 같은 길이다 —
    /// 다음 통화 `start` 의 `prepareForNewCall` 이 이 저장을 기다린 뒤 계정 대화 언어를 맞춘다.
    static func switchAppLanguage(to appLocale: String) {
        LocaleStore.preferred = appLocale
        let save = MemberAPI.enqueuePreferences(preferredLocale: appLocale)
        Task {
            TermsCache.shared.activateLocale(LocaleStore.preferred)
            await TermsCache.shared.refresh()
            try? await save.value
        }
    }
}

/// 지금 언어로는 이 캐릭터와 통화할 수 없다. 통화 시작의 409 와 프로필 `call_locales` 가 같은 모양을 쓴다.
struct CallLanguageBlock: Equatable {
    /// 막힌 콘텐츠 언어 코드(예: "es"). 서버가 안 실었으면 빈 문자열.
    let locale: String
    /// 이 캐릭터와 통화할 수 있는 콘텐츠 언어 코드.
    let available: [String]
}

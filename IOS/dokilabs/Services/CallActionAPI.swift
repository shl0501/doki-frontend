import Foundation

/// 특별 지정 클립(행동 시트). 자동 감정 선택에서 제외된 애교·포즈 계열이 여기로 온다.
/// 백엔드 GET /api/v1/characters/{id}/special-clips — 누르면 즉시 재생한다.
struct CallAction: Decodable, Identifiable, Equatable {
    let id: Int
    let label: String
    let icon: String?
    let description: String?
    let url: String?
    /// `category`는 구 클라이언트 호환 필드이고 `action_category`가 DB 정본이다.
    let serverCategory: String?
    let serverActionCategory: String?
    let clipKey: String?
    let accessTier: String?
    let audienceRating: String?
    let assetRef: String?
    let locked: Bool?
    let lockReason: String?
    let owned: Bool?
    let creditPrice: Int?

    var videoURL: URL? { url.flatMap { URL(string: $0) } }
    var isPaid: Bool { accessTier?.lowercased() == "paid" }
    var isAdult: Bool { audienceRating?.uppercased() == "ADULT" }

    private var resolvedClipKey: String {
        if let clipKey, !clipKey.isEmpty { return clipKey.lowercased() }
        guard let url, let components = URL(string: url)?.pathComponents,
              let callsIndex = components.firstIndex(of: "calls"),
              components.indices.contains(callsIndex + 1) else {
            return ""
        }
        return components[callsIndex + 1].lowercased()
    }

    var actionCategory: CallActionCategory {
        CallActionCategory.resolve(
            serverValue: serverActionCategory ?? serverCategory,
            clipKey: resolvedClipKey
        )
    }

    enum CodingKeys: String, CodingKey {
        case id, label, icon, description, url
        case serverCategory = "category"
        case serverActionCategory = "action_category"
        case clipKey = "clip_key"
        case accessTier = "access_tier"
        case audienceRating = "audience_rating"
        case assetRef = "asset_ref"
        case locked
        case lockReason = "lock_reason"
        case owned
        case creditPrice = "credit_price"
    }

    func unlocked(with url: String) -> Self {
        Self(
            id: id, label: label, icon: icon, description: description, url: url,
            serverCategory: serverCategory, serverActionCategory: serverActionCategory,
            clipKey: clipKey, accessTier: accessTier, audienceRating: audienceRating,
            assetRef: assetRef, locked: false, lockReason: nil, owned: true,
            creditPrice: creditPrice
        )
    }
}

/// 특별 행동 선택창의 네 구역. 클라이언트 폴백은 현재 등록된 clip key 만 명시적으로
/// 분류한다. 새 행동은 서버가 `category` 를 주기 전까지 애교에 들어가므로 영상 이름을
/// 보고 임의로 수위를 추측하지 않는다.
enum CallActionCategory: String, CaseIterable, Identifiable {
    case aegyo
    case touch
    case allure
    case privateContent = "private"

    var id: String { rawValue }

    /// 화면에 띄우는 이름. **분류값(rawValue)과 따로 간다** — 서버·웹·DB 는 여전히
    /// `allure`·`private` 로 주고받고, 바뀌는 것은 앱이 보여 주는 낱말뿐이다.
    ///
    /// 2026-09-29: '섹시'·'프라이빗'·'터치' 를 중립적인 말로 바꿨다. App Store 1.1.4
    /// 재리젝 후 실제 클립을 받아 본 결과 내용은 카페에서 턱 괴고 머리 넘기는 포즈였다 —
    /// 문제는 영상이 아니라 **탭에 적힌 낱말**이었다. 그래서 기능은 그대로 두고 이름만
    /// 고친다. 지우면 행동 6 개가 앱에서 통째로 사라지는데, 그럴 이유가 없다.
    var title: String {
        switch self {
        case .aegyo: "애교"
        case .touch: "장난"
        case .allure: "포즈"
        case .privateContent: "스페셜"
        }
    }

    var description: String {
        switch self {
        case .aegyo: "가볍고 귀여운 반응을 볼 수 있어요."
        case .touch: "장난스럽게 다가오는 반응이에요."
        case .allure: "카메라를 보며 짓는 포즈예요."
        case .privateContent: "더 많은 행동을 준비하고 있어요."
        }
    }

    static func resolve(serverValue: String?, clipKey: String) -> Self {
        if let serverValue {
            switch serverValue.lowercased() {
            case "aegyo", "cute": return .aegyo
            case "touch", "interaction", "interactive": return .touch
            case "allure", "sexy", "flirt", "seductive": return .allure
            case "private", "mature": return .privateContent
            default: break
            }
        }

        let touchKeys: Set<String> = [
            "cheek_cup", "cheek_poke", "cheek_squish", "double_cheek_poke",
        ]
        let allureKeys: Set<String> = [
            "groove_sway", "hair_flip", "hip_pop_pose", "hip_sway",
            "lip_touch_gaze", "over_shoulder_look", "shoulder_tease",
        ]
        if touchKeys.contains(clipKey) { return .touch }
        if allureKeys.contains(clipKey) { return .allure }
        return .aegyo
    }
}

struct CallActionsResponse: Decodable {
    let characterId: Int
    let actions: [CallAction]
    let count: Int

    enum CodingKeys: String, CodingKey {
        case actions, count
        case characterId = "character_id"
    }
}

struct CallActionPurchaseResponse: Decodable {
    let entitlementId: Int
    let assetRef: String
    let creditPrice: Int
    let balance: Int
    let alreadyPurchased: Bool
    let url: String

    enum CodingKeys: String, CodingKey {
        case url, balance
        case entitlementId = "entitlement_id"
        case assetRef = "asset_ref"
        case creditPrice = "credit_price"
        case alreadyPurchased = "already_purchased"
    }
}

enum CallActionAPIError: LocalizedError {
    case server(code: String?, message: String)

    var errorDescription: String? {
        if case .server(_, let message) = self { return message }
        return nil
    }

    var code: String? {
        if case .server(let code, _) = self { return code }
        return nil
    }
}

enum CallActionAPI {
    /// 캐릭터의 활성 고유 행동을 순서대로 불러온다. 실패 시 throw(호출부에서 빈 목록 유지).
    /// `stage` 는 이 통화가 도는 단계다. 단계마다 의상·장소가 통째로 다르므로
    /// 화면이 고른 값을 반드시 넘긴다 — 안 넘기면 서버가 회원 단계로 추측한다.
    static func fetch(characterID: Int, stage: Int?) async throws -> [CallAction] {
        var url = AppConfig.apiBaseURL.appending(path: "/api/v1/characters/\(characterID)/special-clips")
        if let stage {
            url = url.appending(queryItems: [URLQueryItem(name: "stage", value: String(stage))])
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 15
        if let token = TokenStore.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(CallActionsResponse.self, from: data).actions
    }

    static func purchase(
        characterID: Int,
        action: CallAction,
        idempotencyKey: String = UUID().uuidString
    ) async throws -> CallActionPurchaseResponse {
        guard let assetRef = action.assetRef, let price = action.creditPrice else {
            throw CallActionAPIError.server(code: nil, message: "특별행동 구매 정보를 확인하지 못했습니다.")
        }
        let encoded = assetRef.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? assetRef
        let url = AppConfig.apiBaseURL.appending(
            path: "/api/v1/characters/\(characterID)/special-clips/\(encoded)/purchase"
        )
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(idempotencyKey, forHTTPHeaderField: "Idempotency-Key")
        if let token = TokenStore.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "expected_credit_price": price,
        ])
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        guard (200..<300).contains(http.statusCode) else {
            let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let detail = object?["detail"] as? [String: Any]
            throw CallActionAPIError.server(
                code: detail?["code"] as? String,
                message: detail?["message"] as? String ?? "특별행동을 해금하지 못했습니다."
            )
        }
        return try JSONDecoder().decode(CallActionPurchaseResponse.self, from: data)
    }
}

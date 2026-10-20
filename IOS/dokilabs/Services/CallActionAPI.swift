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
    /// 여자친구가 되기 전이라 잠긴 항목. 눌러도 아무 일도 하지 않는다.
    var isGirlfriendLocked: Bool { lockReason?.lowercased() == CallActionsResponse.girlfriendRequired }
    /// 크레딧으로 사면 열리는 항목(여자친구의 스페셜 탭 등).
    var needsPurchase: Bool { locked == true && lockReason?.lowercased() == "purchase_required" }
    var isAdult: Bool {
        audienceRating?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "ADULT"
    }

    /// 스페셜 탭(서버 분류 `private`) 항목을 iOS 에서 보일지. 서버 원격 설정 `ios.private_actions_enabled` 가
    /// 정본이고 기본은 꺼짐(#97 정책 그대로). 켜면 서버도 iOS 에 이 항목을 내려 주기 시작한다 —
    /// 잠긴 채 "N 크레딧"으로 보이고 기존 구매 흐름으로 산다.
    static var privateActionsEnabled: Bool {
        RemoteConfig.bool("ios.private_actions_enabled", fallback: false)
    }

    /// 서버 차단에 더해 iOS에서도 성인·웹 전용 행동을 제외한다.
    /// 등급이 없는 이전 응답은 허용하되 알 수 없는 명시적 등급은 닫는다.
    var isAvailableInApp: Bool {
        isAvailableInApp(privateActionsEnabled: Self.privateActionsEnabled)
    }

    func isAvailableInApp(privateActionsEnabled: Bool) -> Bool {
        if let audienceRating {
            guard audienceRating.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "ALL" else {
                return false
            }
        }
        // mature 는 늘 웹 전용이다. private 은 원격 설정이 켜졌을 때만 앱에서 연다.
        let webOnlyCategories: Set<String> = privateActionsEnabled ? ["mature"] : ["private", "mature"]
        for category in [serverActionCategory, serverCategory].compactMap({ $0 }) {
            if webOnlyCategories.contains(category.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) {
                return false
            }
        }
        return !["identity_verification_required", "adult_required", "platform_restricted"]
            .contains(lockReason?.lowercased() ?? "")
    }

    private var resolvedClipKey: String {
        if let clipKey, !clipKey.isEmpty { return clipKey.lowercased() }
        guard let url, let components = URL(string: url)?.pathComponents,
              let callsIndex = components.firstIndex(of: "calls"),
              components.indices.contains(callsIndex + 1) else {
            return ""
        }
        return components[callsIndex + 1].lowercased()
    }

    /// 이 행동이 들어갈 탭. 서버 `action_category` 가 정본이고, 목록에 없는 값이면 첫 탭이다.
    var actionCategory: CallActionCategory {
        CallActionCategory.resolve(
            actionCategory: serverActionCategory,
            legacyCategory: serverCategory,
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

/// 특별 행동 선택창의 탭 하나.
///
/// 네 분류의 이름·설명은 서버 설정을 따르고 순서는 고정한다. 콘텐츠 노출 제한은 CallAction에서 처리한다.
struct CallActionCategory: Decodable, Identifiable, Hashable {
    let id: String
    /// 언어 코드(ko·en·ja·hi) -> 문구.
    let titles: [String: String]
    let descriptions: [String: String]

    enum CodingKeys: String, CodingKey {
        case id
        case titles = "title"
        case descriptions = "description"
    }

    init(id: String, titles: [String: String], descriptions: [String: String]) {
        self.id = id
        self.titles = titles
        self.descriptions = descriptions
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id).lowercased()
        titles = (try? c.decodeIfPresent([String: String].self, forKey: .titles)) ?? [:]
        descriptions = (try? c.decodeIfPresent([String: String].self, forKey: .descriptions)) ?? [:]
    }

    /// 지금 앱 언어의 이름. 없으면 한국어, 그것도 없으면 id.
    var title: String { Self.localized(titles) ?? id }
    var description: String { Self.localized(descriptions) ?? "" }

    /// 아직 행동이 없는 탭 이름 뒤에 붙는 꼬리.
    static var comingSoonSuffix: String {
        switch String(LocaleStore.preferred.prefix(2)) {
        case "en": " · Coming soon"
        case "ja": " · 準備中"
        case "hi": " · जल्द आ रहा है"
        case "es": " · Próximamente"
        default: " · 준비 중"
        }
    }

    private static func localized(_ table: [String: String]) -> String? {
        let language = String(LocaleStore.preferred.prefix(2))
        if let text = table[language], !text.isEmpty { return text }
        // 그 언어 문구가 없으면 영어, 영어도 없으면 한국어.
        if language != "ko", let text = table["en"], !text.isEmpty { return text }
        if let text = table["ko"], !text.isEmpty { return text }
        return nil
    }

    /// 서버 문구를 반영하고 빠진 탭은 기본값으로 채운다.
    static var all: [CallActionCategory] {
        guard let remote = RemoteConfig.json("action.categories", as: [Failable].self) else { return builtIn }
        return appCategories(from: remote.compactMap(\.value))
    }

    static func appCategories(from candidates: [CallActionCategory]) -> [CallActionCategory] {
        let byID = Dictionary(candidates.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return builtIn.map { byID[$0.id] ?? $0 }
    }

    /// 항목 하나가 깨져도 목록 전체를 버리지 않게 감싼다.
    private struct Failable: Decodable {
        let value: CallActionCategory?
        init(from decoder: Decoder) throws {
            value = try? CallActionCategory(from: decoder)
        }
    }

    /// 앱의 기본 네 탭. 원격 설정이 없거나 일부만 있을 때 사용한다.
    static let builtIn: [CallActionCategory] = [
        CallActionCategory(
            id: "aegyo",
            titles: ["ko": LocaleStore.text("애교"), "en": "Cute", "ja": "かわいい仕草", "hi": "प्यारी अदा", "es": "Ternura"],
            descriptions: [
                "ko": LocaleStore.text("가볍고 귀여운 반응을 볼 수 있어요."), "en": "Light, cute reactions.",
                "ja": "軽くてかわいい反応が見られます。", "hi": "हल्की, प्यारी प्रतिक्रियाएँ।", "es": "Reacciones ligeras y tiernas.",
            ]
        ),
        CallActionCategory(
            id: "touch",
            titles: ["ko": "상호작용", "en": "Interaction", "ja": "インタラクション", "hi": "इंटरैक्शन", "es": "Interacción"],
            descriptions: [
                "ko": LocaleStore.text("장난스럽게 다가오는 반응이에요."), "en": "Playful reactions coming your way.",
                "ja": "いたずらっぽく近づく反応です。", "hi": "शरारती अंदाज़ में पास आने वाली प्रतिक्रियाएँ।", "es": "Reacciones traviesas que se acercan a ti.",
            ]
        ),
        CallActionCategory(
            id: "allure",
            titles: ["ko": "매력", "en": "Charm", "ja": "魅力", "hi": "आकर्षण", "es": "Encanto"],
            descriptions: [
                "ko": LocaleStore.text("카메라를 보며 짓는 포즈예요."), "en": "Poses for the camera.",
                "ja": "カメラを見ながらのポーズです。", "hi": "कैमरे की ओर देखते हुए पोज़।", "es": "Poses mirando a la cámara.",
            ]
        ),
        CallActionCategory(
            id: "private",
            titles: ["ko": "스페셜", "en": "Special", "ja": "スペシャル", "hi": "स्पेशल", "es": "Especial"],
            descriptions: [
                "ko": "더 많은 행동을 준비하고 있어요.", "en": "More actions are on the way.",
                "ja": "もっと多くの動きを準備しています。", "hi": "और भी एक्शन जल्द आ रहे हैं।", "es": "Estamos preparando más acciones.",
            ]
        ),
    ]

    /// 행동 하나를 탭에 넣는다.
    ///
    /// 1. 서버 `action_category` 가 있으면 그것 — 목록에 없는 값이면 **첫 탭**.
    /// 2. 서버가 아무것도 안 줬을 때만 예전 별칭(`category`)·clip key 표로 추측한다.
    ///    표는 현재 등록된 clip key 만 명시적으로 분류하고, 모르는 것은 첫 탭이다.
    static func resolve(
        actionCategory: String?,
        legacyCategory: String?,
        clipKey: String,
        in categories: [CallActionCategory] = all
    ) -> CallActionCategory {
        let list = appCategories(from: categories)
        let first = list.first { $0.id != "private" } ?? list[0]
        func find(_ id: String) -> CallActionCategory? { list.first { $0.id == id } }

        if let raw = actionCategory?.trimmingCharacters(in: .whitespaces).lowercased(), !raw.isEmpty {
            return find(raw) ?? first
        }

        if let raw = legacyCategory?.trimmingCharacters(in: .whitespaces).lowercased(), !raw.isEmpty {
            if let hit = find(raw) { return hit }
            let alias: String? = switch raw {
            case "aegyo", "cute": "aegyo"
            case "touch", "interaction", "interactive": "touch"
            case "allure", "sexy", "flirt", "seductive": "allure"
            case "private", "mature": "private"
            default: nil
            }
            if let alias, let hit = find(alias) { return hit }
        }

        let touchKeys: Set<String> = [
            "cheek_cup", "cheek_poke", "cheek_squish", "double_cheek_poke",
        ]
        let allureKeys: Set<String> = [
            "groove_sway", "hair_flip", "hip_pop_pose", "hip_sway",
            "lip_touch_gaze", "over_shoulder_look", "shoulder_tease",
        ]
        if touchKeys.contains(clipKey), let hit = find("touch") { return hit }
        if allureKeys.contains(clipKey), let hit = find("allure") { return hit }
        return first
    }
}

struct CallActionsResponse: Decodable {
    let characterId: Int
    let actions: [CallAction]
    let count: Int
    /// 서버 관계 단계로 본 여자친구 여부. 예전 서버는 보내지 않는다.
    let girlfriend: Bool?
    /// 시트 전체가 잠긴 이유. 여자친구 전이면 "girlfriend_required".
    /// 모르는 값이 와도 디코딩은 깨지지 않는다 — 문자열 그대로 둔다.
    let lockedReason: String?

    static let girlfriendRequired = "girlfriend_required"

    /// 여자친구가 되기 전이라 특별행동이 통째로 잠겼다.
    var isGirlfriendLocked: Bool { lockedReason?.lowercased() == Self.girlfriendRequired }

    enum CodingKeys: String, CodingKey {
        case actions, count, girlfriend
        case characterId = "character_id"
        case lockedReason = "locked_reason"
    }

    init(characterId: Int, actions: [CallAction], count: Int, girlfriend: Bool?, lockedReason: String?) {
        self.characterId = characterId
        self.actions = actions
        self.count = count
        self.girlfriend = girlfriend
        self.lockedReason = lockedReason
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        characterId = try c.decode(Int.self, forKey: .characterId)
        actions = try c.decode([CallAction].self, forKey: .actions)
        count = (try? c.decodeIfPresent(Int.self, forKey: .count)) ?? actions.count
        girlfriend = (try? c.decodeIfPresent(Bool.self, forKey: .girlfriend)) ?? nil
        lockedReason = (try? c.decodeIfPresent(String.self, forKey: .lockedReason)) ?? nil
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
    static func fetch(
        characterID: Int, stage: Int?, transport: URLSession = .shared,
        privateActionsEnabled: Bool = CallAction.privateActionsEnabled
    ) async throws -> [CallAction] {
        try await fetchList(
            characterID: characterID, stage: stage, transport: transport,
            privateActionsEnabled: privateActionsEnabled
        ).actions
    }

    /// 목록과 함께 시트 전체의 잠금(`locked_reason`)까지 읽는다. 항목은 앱에서 열 수 있는 것만 남긴다.
    static func fetchList(
        characterID: Int, stage: Int?, transport: URLSession = .shared,
        privateActionsEnabled: Bool = CallAction.privateActionsEnabled
    ) async throws -> CallActionsResponse {
        var url = AppConfig.apiBaseURL.appending(path: "/api/v1/characters/\(characterID)/special-clips")
        if let stage {
            url = url.appending(queryItems: [URLQueryItem(name: "stage", value: String(stage))])
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("ios", forHTTPHeaderField: "X-Client-Platform")
        request.timeoutInterval = 15
        if let token = TokenStore.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await transport.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        let decoded = try JSONDecoder().decode(CallActionsResponse.self, from: data)
        let available = decoded.actions.filter { $0.isAvailableInApp(privateActionsEnabled: privateActionsEnabled) }
        return CallActionsResponse(
            characterId: decoded.characterId,
            actions: available,
            count: available.count,
            girlfriend: decoded.girlfriend,
            lockedReason: decoded.lockedReason
        )
    }

    static func purchase(
        characterID: Int,
        action: CallAction,
        idempotencyKey: String = UUID().uuidString
    ) async throws -> CallActionPurchaseResponse {
        guard action.isAvailableInApp else {
            throw CallActionAPIError.server(
                code: "PLATFORM_RESTRICTED",
                message: LocaleStore.text("이 콘텐츠는 앱에서 이용할 수 없어요.")
            )
        }
        guard let assetRef = action.assetRef, let price = action.creditPrice else {
            throw CallActionAPIError.server(code: nil, message: LocaleStore.text("특별행동 구매 정보를 확인하지 못했습니다."))
        }
        let encoded = assetRef.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? assetRef
        let url = AppConfig.apiBaseURL.appending(
            path: "/api/v1/characters/\(characterID)/special-clips/\(encoded)/purchase"
        )
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("ios", forHTTPHeaderField: "X-Client-Platform")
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
                message: detail?["message"] as? String ?? LocaleStore.text("특별행동을 해금하지 못했습니다.")
            )
        }
        return try JSONDecoder().decode(CallActionPurchaseResponse.self, from: data)
    }
}

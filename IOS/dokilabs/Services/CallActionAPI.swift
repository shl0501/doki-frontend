import Foundation

/// 특별 지정 클립(행동 시트). 자동 감정 선택에서 제외된 애교·포즈 계열이 여기로 온다.
/// 백엔드 GET /api/v1/characters/{id}/special-clips — 누르면 즉시 재생한다.
struct CallAction: Decodable, Identifiable, Equatable {
    let id: Int
    let label: String
    let icon: String?
    let description: String?
    let url: String
    /// `category`는 구 클라이언트 호환 필드이고 `action_category`가 DB 정본이다.
    let serverCategory: String?
    let serverActionCategory: String?
    let clipKey: String?
    let accessTier: String?
    let audienceRating: String?

    var videoURL: URL? { URL(string: url) }
    var isPaid: Bool { accessTier?.lowercased() == "paid" }
    var isAdult: Bool { audienceRating?.uppercased() == "ADULT" }

    private var resolvedClipKey: String {
        if let clipKey, !clipKey.isEmpty { return clipKey.lowercased() }
        guard let components = URL(string: url)?.pathComponents,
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

    var title: String {
        switch self {
        case .aegyo: "애교"
        case .touch: "터치"
        case .allure: "섹시"
        case .privateContent: "프라이빗"
        }
    }

    var description: String {
        switch self {
        case .aegyo: "가볍고 귀여운 반응을 볼 수 있어요."
        case .touch: "화면 가까이 다가오는 상호작용이에요."
        case .allure: "분위기가 조금 더 가까워지는 순간이에요."
        case .privateContent: "관계가 깊어지면 새로운 행동이 열려요."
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

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(CallActionsResponse.self, from: data).actions
    }
}

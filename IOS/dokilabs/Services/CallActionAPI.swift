import Foundation

/// 특별 지정 클립(행동 시트). 자동 감정 선택에서 제외된 애교·포즈 계열이 여기로 온다.
/// 백엔드 GET /api/v1/characters/{id}/special-clips — 누르면 즉시 재생한다.
struct CallAction: Decodable, Identifiable, Equatable {
    let id: Int
    let label: String
    let icon: String?
    let description: String?
    let url: String

    var videoURL: URL? { URL(string: url) }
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

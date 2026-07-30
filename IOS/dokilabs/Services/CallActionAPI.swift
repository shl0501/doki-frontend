import Foundation

/// 캐릭터 고유 행동(영상통화에서 유저가 버튼으로 발동). 백엔드 GET /api/v1/characters/{id}/actions.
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
    static func fetch(characterID: Int) async throws -> [CallAction] {
        let url = AppConfig.apiBaseURL.appending(path: "/api/v1/characters/\(characterID)/actions")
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

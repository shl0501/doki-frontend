import Foundation

/// GET /api/v1/members/me/following — 좋아요(팔로우)한 캐릭터.
/// 응답은 탐색 목록과 같은 CharacterListResponse 형태다.
enum FollowAPI {
    struct Row: Decodable {
        let id: Int
        let name: String?
        let handle: String?
        let description: String?
        let profilePhotoURL: String?

        enum CodingKeys: String, CodingKey {
            case id, name, handle, description
            case profilePhotoURL = "profile_photo_url"
        }
    }

    private struct Response: Decodable { let characters: [Row] }

    static func following() async throws -> [Row] {
        await GuestSession.ensure()
        let url = AppConfig.apiBaseURL.appending(path: "/api/v1/members/me/following")
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        if let token = TokenStore.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(Response.self, from: data).characters
    }
}

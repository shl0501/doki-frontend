import Foundation

/// 캐릭터 좋아요(팔로우) 토글.
/// POST/DELETE /api/v1/characters/{id}/follow — MY 탭의 '관심있는 캐릭터'가 이걸 읽는다.
enum FollowActionAPI {
    @discardableResult
    static func setFollowed(characterID: Int, followed: Bool) async -> Bool {
        await GuestSession.ensure()
        let url = AppConfig.apiBaseURL
            .appending(path: "/api/v1/characters/\(characterID)/follow")
        var request = URLRequest(url: url)
        request.httpMethod = followed ? "POST" : "DELETE"
        request.timeoutInterval = 15
        if let token = TokenStore.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        guard let (_, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse else { return false }
        return (200..<300).contains(http.statusCode)
    }
}

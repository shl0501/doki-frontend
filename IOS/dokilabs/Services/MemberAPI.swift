import Foundation

/// GET /api/v1/members/me — 내 정보와 크레딧 잔액.
struct MemberMe: Decodable, Equatable {
    let id: Int
    let email: String?
    let nickname: String?
    let creditBalance: Int
    let followingCount: Int

    enum CodingKeys: String, CodingKey {
        case id, email, nickname
        case creditBalance = "credit_balance"
        case followingCount = "following_count"
    }
}

enum MemberAPI {
    static func me() async throws -> MemberMe {
        await GuestSession.ensure()
        let url = AppConfig.apiBaseURL.appending(path: "/api/v1/members/me")
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        if let token = TokenStore.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(MemberMe.self, from: data)
    }

    /// DELETE /api/v1/members/me — 회원 탈퇴. App Store 심사 요건(5.1.1)이라 앱 내에 필요하다.
    static func deleteAccount() async throws {
        let url = AppConfig.apiBaseURL.appending(path: "/api/v1/members/me")
        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"
        request.timeoutInterval = 15
        if let token = TokenStore.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
    }
}

import Foundation

/// GET /api/v1/members/me — 내 정보와 크레딧 잔액.
struct MemberMe: Decodable, Equatable {
    let id: Int
    let email: String?
    let nickname: String?
    let creditBalance: Int
    let followingCount: Int
    let birthDate: String?
    let gender: String?
    let preferredLocale: String?

    enum CodingKeys: String, CodingKey {
        case id, email, nickname, gender
        case creditBalance = "credit_balance"
        case followingCount = "following_count"
        case birthDate = "birth_date"
        case preferredLocale = "preferred_locale"
    }
}

enum MemberAPI {
    private struct PreferencesBody: Encodable {
        let preferredLocale: String

        enum CodingKeys: String, CodingKey {
            case preferredLocale = "preferred_locale"
        }
    }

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

    /// PATCH /api/v1/members/me — 가입 직후 프로필(닉네임·생년월일·성별) 저장.
    static func updateProfile(nickname: String, birthDate: Date, gender: String) async throws -> MemberMe {
        let url = AppConfig.apiBaseURL.appending(path: "/api/v1/members/me")
        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token = TokenStore.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        request.httpBody = try? JSONSerialization.data(withJSONObject: [
            "nickname": nickname,
            "birth_date": formatter.string(from: birthDate),
            "gender": gender,
        ])
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if http.statusCode == 400 {
            // 서버 검증(만 18세 등) 메시지를 그대로 띄운다.
            struct ErrorBody: Decodable { let detail: String }
            if let body = try? JSONDecoder().decode(ErrorBody.self, from: data) {
                throw ProfileError.rejected(body.detail)
            }
        }
        guard (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(MemberMe.self, from: data)
    }

    /// PATCH /api/v1/members/me/preferences — 가입 프로필과 독립적인 앱 언어 부분 갱신.
    static func updatePreferences(preferredLocale: String) async throws {
        let url = AppConfig.apiBaseURL.appending(path: "/api/v1/members/me/preferences")
        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token = TokenStore.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONEncoder().encode(PreferencesBody(preferredLocale: preferredLocale))
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
    }

    enum ProfileError: LocalizedError {
        case rejected(String)
        var errorDescription: String? {
            if case .rejected(let message) = self { return message }
            return nil
        }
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

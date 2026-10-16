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
    var contentLocale: String? = nil

    enum CodingKeys: String, CodingKey {
        case id, email, nickname, gender
        case creditBalance = "credit_balance"
        case followingCount = "following_count"
        case birthDate = "birth_date"
        case preferredLocale = "preferred_locale"
        case contentLocale = "content_locale"
    }
}

enum MemberAPI {
    static func me(transport: URLSession = .shared) async throws -> MemberMe {
        await GuestSession.ensure()
        let url = AppConfig.apiBaseURL.appending(path: "/api/v1/members/me")
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        if let token = TokenStore.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await transport.data(for: request)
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
            // 서버 검증(만 16세 등) 메시지를 그대로 띄운다.
            struct ErrorBody: Decodable { let detail: String }
            if let body = try? JSONDecoder().decode(ErrorBody.self, from: data) {
                throw ProfileError.rejected(body.detail)
            }
        }
        guard (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(MemberMe.self, from: data)
    }

    private final class PreferenceContext {
        let token = TokenStore.accessToken
        let guest = TokenStore.isGuest
        let generation = TokenStore.sessionGeneration
        var pending: Task<Void, Error>?
        var intent = 0
        var selectedLocale: String?
        var dirty = false
    }
    private static var preferenceOwner: PreferenceContext?
    private static var preferenceSequence = 0

    private static func ownsPreferences(_ owner: PreferenceContext) -> Bool {
        owner.generation == TokenStore.sessionGeneration && owner.token == TokenStore.accessToken && owner.guest == TokenStore.isGuest
    }
    private static func preferenceContext() -> PreferenceContext {
        if let owner = preferenceOwner, ownsPreferences(owner) { return owner }
        let owner = PreferenceContext()
        preferenceSequence &+= 1; owner.intent = preferenceSequence
        preferenceOwner = owner
        return owner
    }
    static var preferenceIntentVersion: Int { preferenceContext().intent }
    static var selectedPreferenceLocale: String? { preferenceContext().selectedLocale }

    /// 두 필드를 선택 단위로 직렬화하고 소유 세션을 고정한다.
    static func updatePreferences(preferredLocale: String, transport: URLSession = .shared) async throws {
        try await enqueuePreferences(preferredLocale: preferredLocale, transport: transport).value
    }

    static func enqueuePreferences(preferredLocale: String, transport: URLSession = .shared) -> Task<Void, Error> {
        guard let content = LocaleStore.contentLocale(for: preferredLocale) else {
            return Task { throw URLError(.badURL) }
        }
        let owner = preferenceContext()
        owner.selectedLocale = preferredLocale
        var bodies = [["content_locale": content]]
        if !owner.guest { bodies.append(["preferred_locale": preferredLocale]) }
        return enqueuePreferenceWrite(bodies, transport: transport)
    }

    static func updateContentLocale(_ contentLocale: String, transport: URLSession = .shared) async throws {
        try await enqueuePreferenceWrite([["content_locale": contentLocale]], transport: transport).value
    }

    static func enqueuePreferenceWrite(
        _ bodies: [[String: String]], transport: URLSession,
        shouldContinue: @escaping @MainActor () -> Bool = { true }
    ) -> Task<Void, Error> {
        let owner = preferenceContext()
        let previous = owner.pending
        preferenceSequence &+= 1
        let version = preferenceSequence
        owner.intent = version; owner.dirty = true
        let task = Task {
            _ = try? await previous?.value
            defer { if owner.intent == version { owner.pending = nil } }
            for body in bodies {
                guard ownsPreferences(owner), owner.intent == version, shouldContinue() else { return }
                do { try await patchPreference(body, transport: transport, accessToken: owner.token) }
                catch {
                    if !ownsPreferences(owner) { return }
                    throw error
                }
            }
            if ownsPreferences(owner), owner.intent == version { owner.dirty = false }
        }
        owner.pending = task
        return task
    }

    static func waitForPreferenceWrites() async throws {
        let owner = preferenceContext()
        while ownsPreferences(owner), let pending = owner.pending {
            let version = owner.intent
            do { try await pending.value }
            catch { if ownsPreferences(owner), owner.intent == version { throw error } }
            if owner.intent == version { return }
        }
    }

    /// 실패 작업은 큐에서 제거하고, 선택값과 미저장 상태로 다음 시도에서 재발급한다.
    static func retryDirtyPreferences(transport: URLSession = .shared) async throws {
        let owner = preferenceContext()
        _ = try? await waitForPreferenceWrites()
        guard ownsPreferences(owner) else { throw URLError(.cancelled) }
        guard owner.dirty else { return }
        if let locale = owner.selectedLocale {
            try await updatePreferences(preferredLocale: locale, transport: transport)
        } else if let content = LocaleStore.contentLocale(for: LocaleStore.preferred) {
            try await updateContentLocale(content, transport: transport)
        }
    }

    static func makePreferenceRequest(
        _ body: [String: String],
        baseURL: URL = AppConfig.apiBaseURL,
        accessToken: String? = TokenStore.accessToken
    ) throws -> URLRequest {
        let url = baseURL.appending(path: "/api/v1/members/me/preferences")
        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let accessToken {
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONEncoder().encode(body)
        return request
    }

    private static func patchPreference(_ body: [String: String], transport: URLSession, accessToken: String?) async throws {
        let request = try makePreferenceRequest(body, accessToken: accessToken)
        let (_, response) = try await transport.data(for: request)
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

import Foundation

/// 회원 약관·마케팅 수신 동의의 서버 원본.
enum ConsentAPI {
    struct Consent: Decodable {
        let termsVersion: Int?
        let requiredTermsAgreedAt: Date?
        let marketingOptIn: Bool
        let marketingUpdatedAt: Date?

        enum CodingKeys: String, CodingKey {
            case termsVersion = "terms_version"
            case requiredTermsAgreedAt = "required_terms_agreed_at"
            case marketingOptIn = "marketing_opt_in"
            case marketingUpdatedAt = "marketing_updated_at"
        }
    }

    struct Response: Decodable {
        let currentVersion: Int
        let consent: Consent?

        enum CodingKeys: String, CodingKey {
            case currentVersion = "current_version"
            case consent
        }
    }

    static func fetch() async throws -> Response {
        try await send(path: "/api/v1/members/me/consent", method: "GET", body: nil)
    }

    /// 가입 직후 필수 약관과 선택 마케팅 동의를 한 트랜잭션으로 기록한다.
    static func accept(termsVersion: Int, marketingOptIn: Bool) async throws -> Response {
        try await send(
            path: "/api/v1/members/me/consent",
            method: "PUT",
            body: [
                "terms_version": termsVersion,
                "marketing_opt_in": marketingOptIn,
                "source": "ios",
                "locale": LocaleStore.preferred,
                "jurisdiction": "GLOBAL",
            ]
        )
    }

    /// 설정에서 마케팅 수신 상태만 바꾸고 철회·재동의 이력을 남긴다.
    static func updateMarketing(_ optIn: Bool) async throws -> Response {
        try await send(
            path: "/api/v1/members/me/consent/marketing",
            method: "PATCH",
            body: ["marketing_opt_in": optIn, "source": "ios"]
        )
    }

    /// 401 이면 토큰을 한 번 갱신하고 다시 보낸다. 그래도 401 이면 세션이 끝난 것이다 —
    /// 다른 서버에서 받은 토큰이 Keychain 에 남은 경우(빌드가 가리키는 서버가 바뀜)가 그렇다.
    private static func send(
        path: String,
        method: String,
        body: [String: Any]?,
        retried: Bool = false
    ) async throws -> Response {
        let url = AppConfig.apiBaseURL.appending(path: path)
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let token = TokenStore.accessToken
        if let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if http.statusCode == 401 {
            guard !retried else { throw AuthAPIError.sessionRejected }
            await GuestSession.refresh(ifCurrentTokenIs: token)
            return try await send(path: path, method: method, body: body, retried: true)
        }
        guard (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .flexibleISO8601
        return try decoder.decode(Response.self, from: data)
    }
}

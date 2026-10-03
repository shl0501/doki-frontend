import Foundation

/// GET /api/v1/identity/me — 이 회원의 휴대폰 본인인증 상태.
///
/// 인증 자체는 앱에서 하지 않는다. 포트원 본인인증창은 웹에서만 열리므로, 앱은 상태를
/// 보여 주고 웹의 `/identity-verification` 으로 보내는 데서 멈춘다. 인증 결과는 회원
/// 계정에 묶이니 웹에서 끝내고 돌아오면 여기서 바로 "완료"로 읽힌다.
enum IdentityAPI {
    struct Status: Decodable {
        let verified: Bool
        let isAdult: Bool

        enum CodingKeys: String, CodingKey {
            case verified
            case isAdult = "is_adult"
        }
    }

    static func me() async throws -> Status {
        let url = AppConfig.apiBaseURL.appending(path: "/api/v1/identity/me")
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        if let token = TokenStore.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(Status.self, from: data)
    }

    /// 웹 본인인증 화면. 앱 안에서 못 하는 일을 넘기는 유일한 출구다.
    static var verificationPageURL: URL {
        AppConfig.webBaseURL.appending(path: "/identity-verification")
    }
}

import Foundation

struct AuthMember: Codable, Equatable {
    let id: Int
    let email: String?
    let nickname: String?
    let birthDate: String?
    let gender: String?

    enum CodingKeys: String, CodingKey {
        case id, email, nickname, gender
        case birthDate = "birth_date"
    }
}

struct GoogleAuthRequest: Encodable {
    let idToken: String

    enum CodingKeys: String, CodingKey {
        case idToken = "id_token"
    }
}

struct KakaoAuthRequest: Encodable {
    let accessToken: String

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
    }
}

struct GoogleAuthResponse: Decodable {
    let accessToken: String
    /// 액세스 토큰(7일)이 만료됐을 때 세션을 이어 줄 열쇠(14일, 회전식).
    /// 예전에는 받고도 버렸다 — 만료 때마다 로그인이 풀리던 원인 중 하나다.
    let refreshToken: String?
    let isNewUser: Bool
    let member: AuthMember

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case isNewUser = "is_new_user"
        case member
    }
}

enum AuthAPIError: LocalizedError {
    case invalidResponse
    case server(message: String)
    case sessionRejected

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return LocaleStore.text("서버 응답을 처리할 수 없습니다.")
        case .server(let message):
            return message
        case .sessionRejected:
            return LocaleStore.text("로그인 세션이 만료됐습니다. 다시 로그인해 주세요.")
        }
    }
}

enum AuthAPI {
    static func exchangeAppleIDToken(_ idToken: String) async throws -> GoogleAuthResponse {
        try await exchange(GoogleAuthRequest(idToken: idToken), token: idToken, path: "/api/v1/auth/apple", provider: "Apple")
    }

    static func exchangeGoogleIDToken(_ idToken: String) async throws -> GoogleAuthResponse {
        try await exchange(GoogleAuthRequest(idToken: idToken), token: idToken, path: "/api/v1/auth/google", provider: "Google")
    }

    static func exchangeKakaoToken(_ accessToken: String) async throws -> GoogleAuthResponse {
        try await exchange(KakaoAuthRequest(accessToken: accessToken), token: accessToken, path: "/api/v1/auth/kakao", provider: "Kakao")
    }

    /// 게스트 세션 발급. 대화 목록·이력 API 는 인증이 필수라(get_required_member_id)
    /// 게스트도 실제 토큰을 받아 둬야 한다.
    static func signInAsGuest() async throws -> GoogleAuthResponse {
        let url = AppConfig.apiBaseURL.appending(path: "/api/v1/auth/guest")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data("{}".utf8)
        request.timeoutInterval = 15

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            throw AuthAPIError.server(message: LocaleStore.text("게스트 로그인에 실패했습니다."))
        }
        return try JSONDecoder().decode(GoogleAuthResponse.self, from: data)
    }

    /// POST /api/v1/auth/refresh — 만료된 액세스 토큰을 리프레시 토큰으로 살린다.
    /// 서버가 리프레시 토큰도 회전해 주므로 응답의 두 토큰을 모두 다시 저장해야 한다.
    static func refreshSession(refreshToken: String) async throws -> GoogleAuthResponse {
        let url = AppConfig.apiBaseURL.appending(path: "/api/v1/auth/refresh")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["refresh_token": refreshToken])
        request.timeoutInterval = 15

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AuthAPIError.server(message: LocaleStore.text("세션 갱신에 실패했습니다."))
        }
        if http.statusCode == 401 || http.statusCode == 403 {
            throw AuthAPIError.sessionRejected
        }
        guard (200..<300).contains(http.statusCode) else {
            throw AuthAPIError.server(message: LocaleStore.text("세션 갱신에 실패했습니다."))
        }
        return try JSONDecoder().decode(GoogleAuthResponse.self, from: data)
    }

    private static func exchange<Body: Encodable>(
        _ body: Body,
        token: String,
        path: String,
        provider: String
    ) async throws -> GoogleAuthResponse {
        let url = AppConfig.apiBaseURL.appending(path: path)
        AuthLog.info("\(provider) exchange start | url=\(url.absoluteString) | \(AuthLog.tokenFingerprint(token))")

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        request.timeoutInterval = 15

        let data: Data
        let response: URLResponse

        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let error as URLError {
            AuthLog.error("\(provider) network error | code=\(error.code.rawValue) \(error.localizedDescription)")
            throw AuthAPIError.server(message: networkMessage(for: error))
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            AuthLog.error("\(provider) invalid response type")
            throw AuthAPIError.invalidResponse
        }

        guard (200..<300).contains(httpResponse.statusCode) else {
            // 성공 응답에는 access/refresh token이 들어 있다. 응답 본문을 공통 로그로
            // 남기면 디버그 로그만으로 회원 세션을 탈취할 수 있으므로, 오류일 때만
            // 서버 메시지를 제한적으로 기록한다.
            let bodyPreview = String(data: data.prefix(500), encoding: .utf8) ?? "<binary>"
            AuthLog.error("\(provider) response | status=\(httpResponse.statusCode) body=\(bodyPreview)")
            throw AuthAPIError.server(
                message: serverErrorMessage(from: data, statusCode: httpResponse.statusCode, provider: provider)
            )
        }

        AuthLog.info("\(provider) response | status=\(httpResponse.statusCode) bytes=\(data.count)")

        do {
            let decoded = try JSONDecoder().decode(GoogleAuthResponse.self, from: data)
            AuthLog.info("\(provider) decode success | memberId=\(decoded.member.id) isNewUser=\(decoded.isNewUser)")
            return decoded
        } catch {
            AuthLog.error("\(provider) decode failed | \(error.localizedDescription)")
            throw AuthAPIError.invalidResponse
        }
    }

    private static func serverErrorMessage(from data: Data, statusCode: Int, provider: String) -> String {
        struct ErrorBody: Decodable {
            let detail: DetailValue?

            enum DetailValue: Decodable {
                case string(String)
                case items([ValidationItem])

                init(from decoder: Decoder) throws {
                    let container = try decoder.singleValueContainer()
                    if let value = try? container.decode(String.self) {
                        self = .string(value)
                        return
                    }
                    self = .items(try container.decode([ValidationItem].self))
                }
            }

            struct ValidationItem: Decodable {
                let msg: String
            }
        }

        if let body = try? JSONDecoder().decode(ErrorBody.self, from: data) {
            switch body.detail {
            case .string(let message) where !message.isEmpty:
                return localizedServerDetail(message, provider: provider)
            case .items(let items) where !items.isEmpty:
                return items.map(\.msg).joined(separator: "\n")
            default:
                break
            }
        }

        return userFacingMessage(for: statusCode, provider: provider)
    }

    private static func localizedServerDetail(_ detail: String, provider: String) -> String {
        if detail == "Authentication failed" {
            return LocaleStore.text("{n} 로그인 인증에 실패했습니다.").replacingOccurrences(of: "{n}", with: "\(provider)")
        }
        return detail
    }

    private static func networkMessage(for error: URLError) -> String {
        switch error.code {
        case .cannotFindHost, .dnsLookupFailed:
            return LocaleStore.text("로그인 서버 주소를 찾을 수 없습니다. API 주소를 확인해 주세요.")
        case .cannotConnectToHost, .networkConnectionLost, .notConnectedToInternet:
            return LocaleStore.text("로그인 서버에 연결할 수 없습니다. 백엔드가 실행 중인지 확인해 주세요.")
        case .timedOut:
            return LocaleStore.text("로그인 서버 응답이 지연되고 있습니다. 잠시 후 다시 시도해 주세요.")
        default:
            return LocaleStore.text("네트워크 오류로 로그인에 실패했습니다.")
        }
    }

    private static func userFacingMessage(for statusCode: Int, provider: String) -> String {
        switch statusCode {
        case 401:
            return LocaleStore.text("{n} 로그인 인증에 실패했습니다.").replacingOccurrences(of: "{n}", with: "\(provider)")
        case 404:
            return LocaleStore.text("로그인 서버에 연결할 수 없습니다.")
        case 422:
            return LocaleStore.text("로그인 요청 형식이 올바르지 않습니다.")
        default:
            return LocaleStore.text("로그인에 실패했습니다.")
        }
    }
}

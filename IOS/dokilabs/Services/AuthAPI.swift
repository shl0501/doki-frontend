import Foundation

struct AuthMember: Codable, Equatable {
    let id: Int
    let email: String?
    let nickname: String?
}

struct GoogleAuthRequest: Encodable {
    let idToken: String

    enum CodingKeys: String, CodingKey {
        case idToken = "id_token"
    }
}

struct GoogleAuthResponse: Decodable {
    let accessToken: String
    let isNewUser: Bool
    let member: AuthMember

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case isNewUser = "is_new_user"
        case member
    }
}

enum AuthAPIError: LocalizedError {
    case invalidResponse
    case server(message: String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "서버 응답을 처리할 수 없습니다."
        case .server(let message):
            return message
        }
    }
}

enum AuthAPI {
    static func exchangeGoogleIDToken(_ idToken: String) async throws -> GoogleAuthResponse {
        var request = URLRequest(url: AppConfig.apiBaseURL.appending(path: "/api/v1/auth/google"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(GoogleAuthRequest(idToken: idToken))

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw AuthAPIError.invalidResponse
        }

        guard (200..<300).contains(httpResponse.statusCode) else {
            throw AuthAPIError.server(message: userFacingMessage(for: httpResponse.statusCode))
        }

        return try JSONDecoder().decode(GoogleAuthResponse.self, from: data)
    }

    private static func userFacingMessage(for statusCode: Int) -> String {
        switch statusCode {
        case 401:
            return "Google 로그인 인증에 실패했습니다."
        case 404:
            return "로그인 서버에 연결할 수 없습니다."
        case 422:
            return "로그인 요청 형식이 올바르지 않습니다."
        default:
            return "로그인에 실패했습니다."
        }
    }
}

import Foundation

/// 공지사항과 운영 설정. 둘 다 DB 가 원본이라 앱 업데이트 없이 바뀐다.
enum SystemAPI {
    struct Notice: Decodable, Identifiable {
        let id: Int
        let title: String
        let body: String
        let isPinned: Bool
        let createdAt: String

        enum CodingKeys: String, CodingKey {
            case id, title, body
            case isPinned = "is_pinned"
            case createdAt = "created_at"
        }
    }

    static func notices() async -> [Notice] {
        struct Response: Decodable { let notices: [Notice] }
        guard let data = await get(path: "/api/v1/notices"),
              let decoded = try? JSONDecoder().decode(Response.self, from: data)
        else { return [] }
        return decoded.notices
    }

    private static let configCacheKey = "dokilabs.appConfig"

    /// 운영 설정. 서버 실패 시 마지막 캐시 → 내장 기본값 순으로 떨어진다.
    static func config() async -> [String: String] {
        if let data = await get(path: "/api/v1/app/config"),
           let decoded = try? JSONDecoder().decode([String: String].self, from: data) {
            UserDefaults.standard.set(decoded, forKey: configCacheKey)
            return decoded
        }
        return UserDefaults.standard.dictionary(forKey: configCacheKey) as? [String: String] ?? [:]
    }

    static let fallbackSupportEmail = "support@dokilabs.com"

    private static func get(path: String) async -> Data? {
        let url = AppConfig.apiBaseURL.appending(path: path)
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode)
        else { return nil }
        return data
    }
}

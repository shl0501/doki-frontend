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
           let decoded = try? JSONDecoder().decode([String: LooseString].self, from: data).mapValues(\.value) {
            UserDefaults.standard.set(decoded, forKey: configCacheKey)
            return decoded
        }
        return UserDefaults.standard.dictionary(forKey: configCacheKey) as? [String: String] ?? [:]
    }

    /// 설정 값은 문자열이 원칙이지만 bool·숫자가 섞여 와도 설정 전체를 버리지 않는다
    /// (`payment.iap_enabled: true` 하나 때문에 가격·최소 버전까지 못 읽는 일을 막는다).
    private struct LooseString: Decodable {
        let value: String
        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let s = try? c.decode(String.self) { value = s }
            else if let b = try? c.decode(Bool.self) { value = b ? "true" : "false" }
            else if let i = try? c.decode(Int.self) { value = String(i) }
            else if let d = try? c.decode(Double.self) { value = String(d) }
            else { value = "" }
        }
    }

    static let fallbackSupportEmail = "owner@example.com"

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

import Foundation

/// 스테이지 클리어 뒤 앱 안 피드백(2026-10-23). 별점 1~5·한 줄 의견을 받고, 처음 낸 회원에게 한 번 무상
/// 크레딧을 준다(얼마인지는 서버 `promo.feedback.reward`).
///
/// 스토어 리뷰와 엮지 않는다 — App Store 리뷰에 보상을 거는 건 정책 위반이다. 보낸 뒤 높은 별점이면
/// 시스템 리뷰 창을 따로 띄울 뿐이다(`asksStoreReview`).
///
/// 묻는 횟수(2026-10-24, api-svc 152): 그냥 닫으면 서버에 알리고(`dismiss`), 서버가 며칠 뒤 다시·최대
/// 세 번까지만 `ask` 를 true 로 준다. 냈으면 끝.
struct FeedbackStatus: Decodable, Equatable, Identifiable {
    let enabled: Bool
    let reward: Int
    let submitted: Bool
    /// 서버가 정한 "지금 물어도 되나". 152 전 서버는 안 주므로 nil 이면 예전 규칙.
    let ask: Bool?

    var id: Int { reward }
    var shouldAsk: Bool { ask ?? (enabled && !submitted) }

    init(enabled: Bool, reward: Int, submitted: Bool, ask: Bool? = nil) {
        self.enabled = enabled
        self.reward = reward
        self.submitted = submitted
        self.ask = ask
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = (try? c.decodeIfPresent(Bool.self, forKey: .enabled)) ?? false
        reward = max(0, (try? c.decodeIfPresent(Int.self, forKey: .reward)) ?? 0)
        submitted = (try? c.decodeIfPresent(Bool.self, forKey: .submitted)) ?? false
        ask = try? c.decodeIfPresent(Bool.self, forKey: .ask)
    }

    private enum CodingKeys: String, CodingKey { case enabled, reward, submitted, ask }
}

struct FeedbackClaim: Decodable, Equatable {
    let granted: Int
    /// 이미 냈다. granted 는 0 이다.
    let already: Bool

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        granted = max(0, (try? c.decodeIfPresent(Int.self, forKey: .granted)) ?? 0)
        already = (try? c.decodeIfPresent(Bool.self, forKey: .already)) ?? false
    }

    private enum CodingKeys: String, CodingKey { case granted, already }

    /// 이 별점 이상이면 보낸 뒤 시스템 리뷰 창을 띄운다(보상과 무관).
    static func asksStoreReview(rating: Int) -> Bool { rating >= 4 }
}

enum FeedbackAPI {
    private static let path = "/api/v1/members/me/feedback"

    static func status(transport: URLSession = .shared) async throws -> FeedbackStatus {
        let data = try await send(method: "GET", body: nil, transport: transport)
        return try JSONDecoder().decode(FeedbackStatus.self, from: data)
    }

    static func submit(rating: Int, comment: String, transport: URLSession = .shared) async throws -> FeedbackClaim {
        let data = try await send(method: "POST", body: body(rating: rating, comment: comment, locale: LocaleStore.preferred), transport: transport)
        return try JSONDecoder().decode(FeedbackClaim.self, from: data)
    }

    /// 그냥 닫았다. 서버가 며칠 뒤·최대 세 번까지만 다시 묻게 센다.
    static func dismiss(transport: URLSession = .shared) async throws {
        _ = try await send(method: "POST", suffix: "/dismiss", body: Data("{}".utf8), transport: transport)
    }

    static func body(rating: Int, comment: String, locale: String) -> Data {
        let text = String(comment.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1000))
        let row: [String: Any] = [
            "rating": min(5, max(1, rating)),
            "comment": text.isEmpty ? NSNull() : text,
            "platform": "ios",
            "locale": locale,
        ]
        return (try? JSONSerialization.data(withJSONObject: row)) ?? Data("{}".utf8)
    }

    private static func send(method: String, suffix: String = "", body: Data?, transport: URLSession) async throws -> Data {
        func once() async throws -> (Data, Int, String?) {
            var request = URLRequest(url: AppConfig.apiBaseURL.appending(path: path + suffix))
            request.httpMethod = method
            request.timeoutInterval = 15
            let token = TokenStore.accessToken
            if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
            if let body {
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.httpBody = body
            }
            let (data, response) = try await transport.data(for: request)
            return (data, (response as? HTTPURLResponse)?.statusCode ?? -1, token)
        }
        var (data, status, token) = try await once()
        if status == 401 {
            await GuestSession.refresh(ifCurrentTokenIs: token)
            (data, status, token) = try await once()
        }
        guard (200..<300).contains(status) else { throw AttendanceAPIError.rejected(code: AttendanceAPI.errorCode(from: data)) }
        return data
    }
}

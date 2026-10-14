import Foundation

/// 크레딧·결제 이력은 서버가 정본이다. 결제 화면이 비활성화된 동안에도
/// 이 API를 붙여 두면 잔액/이력 표시가 로컬 샘플과 섞이지 않는다.
struct CreditHistoryItem: Decodable, Identifiable {
    let id: Int
    let transactionType: String?
    let changeAmount: Int?
    let paidAmount: Int?
    let freeAmount: Int?
    let createdAt: Date
    let expiresAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case transactionType = "transaction_type"
        case changeAmount = "change_amount"
        case paidAmount = "paid_amount"
        case freeAmount = "free_amount"
        case createdAt = "created_at"
        case expiresAt = "expires_at"
    }

    var isCredit: Bool { (changeAmount ?? 0) >= 0 }
    var expiryText: String {
        guard let expiresAt else { return LocaleStore.text("유효기간 없음") }
        return LocaleStore.text("유효기간 {date}").replacingOccurrences(of: "{date}", with: Self.dateFormatter.string(from: expiresAt))
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "yyyy. M. d."
        return formatter
    }()
}

enum CreditAPI {
    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let value = try decoder.singleValueContainer().decode(String.self)
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = formatter.date(from: value) { return date }
            formatter.formatOptions = [.withInternetDateTime]
            if let date = formatter.date(from: value) { return date }
            throw DecodingError.dataCorruptedError(in: try decoder.singleValueContainer(), debugDescription: "Invalid date: \(value)")
        }
        return decoder
    }()

    static func history() async throws -> [CreditHistoryItem] {
        await GuestSession.ensure()
        let url = AppConfig.apiBaseURL.appending(path: "/api/v1/members/me/payments")
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        if let token = TokenStore.accessToken { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        struct Envelope: Decodable { let items: [CreditHistoryItem] }
        return try decoder.decode(Envelope.self, from: data).items
    }
}

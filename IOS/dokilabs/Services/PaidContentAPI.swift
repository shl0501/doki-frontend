import Foundation

/// 유료 콘텐츠(숏츠 한 편 = 같은 게시글) 한 편을 사는 데 필요한 값.
///
/// **앱은 서버가 준 필드만 본다** — `is_paid`·`locked`·`product_id`·`price_version`·
/// `unlock_cost`. 유료 편을 더하거나 빼거나 값을 바꿔도 앱을 고칠 일이 없게 하려고,
/// 어느 편이 유료인지·얼마인지를 앱 안에 적지 않는다.
struct PaidOffer: Equatable {
    let productID: Int
    let priceVersion: Int
    let price: Int

    /// 잠긴 유료 콘텐츠의 상품. 무료거나 이미 샀으면 nil, 상품 정보가 모자라도 nil
    /// (살 수 없는 것을 사라고 하지 않는다).
    init?(isPaid: Bool, locked: Bool, productID: Int?, priceVersion: Int?, price: Int?) {
        guard isPaid, locked,
              let productID, productID > 0,
              let priceVersion, priceVersion > 0,
              let price, price > 0
        else { return nil }
        self.productID = productID
        self.priceVersion = priceVersion
        self.price = price
    }
}

/// 구매 실패를 화면이 할 일로 바꾼 것.
enum PaidPurchaseFailure: Equatable {
    /// 402 INSUFFICIENT_CREDIT. 서버가 알려 준 지금 잔액이 있으면 함께.
    case insufficient(available: Int?)
    /// 401 — 로그인이 풀렸다.
    case login
    /// 403 IDENTITY_VERIFICATION_REQUIRED — 본인인증부터.
    case verify
    /// 403 ADULT_REQUIRED — 미성년.
    case minor
    /// 409 PRICE_CHANGED — 보고 누른 가격이 지금 가격과 다르다. 결제되지 않았다.
    case priceChanged
    case other(String?)
}

struct PaidPurchaseError: Error {
    let failure: PaidPurchaseFailure
}

struct PaidPurchaseResult: Decodable {
    let balance: Int?
    let unlockedShortsIDs: [Int]
    let alreadyPurchased: Bool

    enum CodingKeys: String, CodingKey {
        case balance
        case unlockedShortsIDs = "unlocked_shorts_ids"
        case alreadyPurchased = "already_purchased"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        balance = try? c.decodeIfPresent(Int.self, forKey: .balance)
        unlockedShortsIDs = (try? c.decodeIfPresent([Int].self, forKey: .unlockedShortsIDs)) ?? []
        alreadyPurchased = (try? c.decodeIfPresent(Bool.self, forKey: .alreadyPurchased)) ?? false
    }
}

enum PaidContentAPI {
    /// 한 번 누른 구매를 다시 눌러도 한 번만 사게 하는 키. 시트를 열 때마다 새로 만든다.
    static func newPurchaseKey() -> String {
        "shorts-\(UUID().uuidString.lowercased())"
    }

    /// POST /api/v1/products/{product_id}/purchase
    ///
    /// 가격과 가격 버전을 같이 보낸다 — 그 사이 가격이 바뀌었으면 서버가 409 로 막고
    /// 결제하지 않는다. 실패는 `PaidPurchaseError` 로 던진다.
    static func purchase(_ offer: PaidOffer, idempotencyKey: String) async throws -> PaidPurchaseResult {
        let url = AppConfig.apiBaseURL.appending(path: "/api/v1/products/\(offer.productID)/purchase")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(idempotencyKey, forHTTPHeaderField: "Idempotency-Key")
        if let token = TokenStore.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "expected_credit_price": offer.price,
            "expected_price_version": offer.priceVersion,
        ])

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw PaidPurchaseError(failure: .other(nil))
        }
        guard let http = response as? HTTPURLResponse else {
            throw PaidPurchaseError(failure: .other(nil))
        }
        guard (200..<300).contains(http.statusCode) else {
            throw PaidPurchaseError(failure: failure(status: http.statusCode, body: data))
        }
        return try JSONDecoder().decode(PaidPurchaseResult.self, from: data)
    }

    /// 서버 오류 본문(`{"detail": {"code": ..., ...}}`)을 화면이 할 일로 바꾼다.
    static func failure(status: Int, body: Data) -> PaidPurchaseFailure {
        let object = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
        let detail = object?["detail"] as? [String: Any]
        let code = detail?["code"] as? String
        switch code {
        case "INSUFFICIENT_CREDIT":
            return .insufficient(available: detail?["available"] as? Int)
        case "IDENTITY_VERIFICATION_REQUIRED":
            return .verify
        case "ADULT_REQUIRED":
            return .minor
        case "PRICE_CHANGED":
            return .priceChanged
        default:
            break
        }
        if status == 401 { return .login }
        if status == 402 { return .insufficient(available: nil) }
        if status == 409 { return .priceChanged }
        return .other(detail?["message"] as? String ?? object?["detail"] as? String)
    }
}

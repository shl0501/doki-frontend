import Foundation

/// 통화 크레딧 규칙(2026-10-21 계약)의 앱 쪽 조각.
///
///     스테이지 도전        새 통화를 열 때 `price.call_credit_cost` 를 서버가 뗀다
///     여자친구 통화         1분에 `price.girlfriend_call_per_minute` — 앞으로만 1분씩 산다
///     부족하면             서버가 402 INSUFFICIENT_CREDIT(required·available)로 막는다
///
/// 값을 세는 건 전부 서버다. 앱은 402 를 알아보고, 다음 1분을 언제 살지만 정한다.

/// 크레딧이 모자라 서버가 거절했다(402 `INSUFFICIENT_CREDIT`).
///
/// 통화 시작·tick·턴·오프닝·reaction 이 모두 같은 모양으로 돌려준다. 다른 실패와 섞으면
/// "통화가 안 된다"로만 보이고, 충전하면 된다는 걸 알릴 수 없다.
struct InsufficientCreditError: LocalizedError, Equatable {
    let required: Int?
    let available: Int?

    static let code = "INSUFFICIENT_CREDIT"

    var errorDescription: String? {
        guard let required else { return LocaleStore.text("크레딧이 부족해요") }
        return LocaleStore.text("크레딧이 부족해요 (필요 {n})").replacingOccurrences(of: "{n}", with: "\(required)")
    }

    /// `{"detail":{"code":"INSUFFICIENT_CREDIT","required":N,"available":M}}` 를 알아본다.
    /// 402 가 아니거나 code 가 다르면 nil — 다른 402(구독 등)를 크레딧 부족으로 읽지 않는다.
    static func parse(status: Int, data: Data) -> InsufficientCreditError? {
        guard status == 402,
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let detail = root["detail"] as? [String: Any] else { return nil }
        // 스트림 쪽 오류 몸통은 detail.error.code 로 오기도 한다.
        let nested = detail["error"] as? [String: Any]
        let code = detail["code"] as? String ?? nested?["code"] as? String
        guard code == Self.code else { return nil }
        return InsufficientCreditError(
            required: intValue(detail["required"] ?? nested?["required"]),
            available: intValue(detail["available"] ?? nested?["available"])
        )
    }

    /// 어느 경로(통화 API·턴 스트림·예전 전송)에서 왔든 크레딧 부족인가.
    static func matches(_ error: Error) -> Bool {
        if error is InsufficientCreditError { return true }
        if let stream = error as? ConversationStreamAPI.StreamError { return stream.isInsufficientCredit }
        if case CallSessionError.insufficientCredit = error { return true }
        return false
    }

    private static func intValue(_ raw: Any?) -> Int? {
        if let value = raw as? Int { return value }
        if let value = raw as? Double { return Int(value) }
        if let value = raw as? String { return Int(value) }
        return nil
    }
}

/// 여자친구 통화의 이용권. 통화 시작 응답의 `billing` 과 tick 응답이 같은 모양을 준다.
///
/// 여자친구 통화가 아니거나 가격이 0 이면 서버가 `billing: null`(tick 은 `per_minute: 0`)을 준다.
struct CallBilling: Decodable, Equatable {
    let perMinute: Int
    /// 여기까지는 이미 냈다. 이 시각 5초 전에 다음 1분을 산다.
    let billedUntil: Date?
    let billedMinutes: Int?

    enum CodingKeys: String, CodingKey {
        case perMinute = "per_minute"
        case billedUntil = "billed_until"
        case billedMinutes = "billed_minutes"
    }

    init(perMinute: Int, billedUntil: Date?, billedMinutes: Int?) {
        self.perMinute = perMinute
        self.billedUntil = billedUntil
        self.billedMinutes = billedMinutes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        perMinute = (try? c.decodeIfPresent(Int.self, forKey: .perMinute)) ?? 0
        billedMinutes = try? c.decodeIfPresent(Int.self, forKey: .billedMinutes)
        // 날짜 하나가 어긋나도 응답 전체를 버리지 않는다 — 그러면 통화 시작이 실패로 보인다.
        let raw = try? c.decodeIfPresent(String.self, forKey: .billedUntil)
        billedUntil = raw.flatMap(Self.parseDate)
    }

    nonisolated static func parseDate(_ raw: String) -> Date? {
        for options: ISO8601DateFormatter.Options in [
            [.withInternetDateTime, .withFractionalSeconds],
            [.withInternetDateTime],
        ] {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = options
            if let date = formatter.date(from: raw) { return date }
        }
        return nil
    }

    /// 분당 과금이 실제로 도는가.
    var isMetered: Bool { perMinute > 0 && billedUntil != nil }
}

/// `POST /api/v1/calls/{id}/tick` 의 결과.
enum CallTickResult: Equatable {
    /// 200. 받은 이용권으로 다음 tick 을 잡는다. `per_minute: 0` 이면 더 살 것이 없다.
    case billed(CallBilling, creditBalance: Int?)
    case insufficient(InsufficientCreditError)
    /// 망·서버 오류. 15초 뒤 다시 묻는다.
    case failed
}

/// 다음 1분을 언제 살지. 화면과 떼어 둬야 시험할 수 있다.
enum CallBillingSchedule {
    /// 이용권이 끝나기 이만큼 전에 산다. 끝난 뒤에 사면 그 사이 턴이 402 를 맞을 수 있다.
    static let leadSeconds: TimeInterval = 5
    /// tick 이 실패했을 때 다시 묻는 간격.
    static let retrySeconds: TimeInterval = 15
    /// 너무 촘촘히 묻지 않는다. 폰 시계가 서버보다 빠르면 "아직 이용 중"이 돌아와
    /// 같은 billed_until 로 곧바로 다시 묻게 된다.
    static let minimumSeconds: TimeInterval = 5

    /// 다음 tick 까지 기다릴 초. nil 이면 과금이 없는 통화라 tick 하지 않는다.
    static func nextDelay(for billing: CallBilling?, now: Date, lastTickFailed: Bool = false) -> TimeInterval? {
        guard let billing, billing.isMetered, let until = billing.billedUntil else { return nil }
        if lastTickFailed { return retrySeconds }
        return max(until.timeIntervalSince(now) - leadSeconds, minimumSeconds)
    }
}

enum CallCreditPricing {
    /// 여자친구 통화 1분 가격. 서버 원격 설정이 원본이고 0 이면 과금하지 않는다.
    static var girlfriendPerMinute: Int { PricingConfig.value("girlfriend_call_per_minute") }

    /// "1분 30크레딧" 같은 작은 안내.
    static func perMinuteLabel(_ perMinute: Int) -> String {
        LocaleStore.text("1분 {n}크레딧").replacingOccurrences(of: "{n}", with: "\(perMinute)")
    }
}

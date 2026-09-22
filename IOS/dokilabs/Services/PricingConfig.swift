import Foundation

/// 크레딧 비용·구독가 등 가격 값. RemoteConfig(app_config)의 `price.*` 키를 읽는다.
///
/// 값이 없으면 0 — 가격을 앱에 박아 두지 않는다는 원칙이라, 정해지기 전의
/// 기본값이 0 이다.
enum PricingConfig {
    static func value(_ key: String) -> Int {
        RemoteConfig.int("price.\(key)")
    }

    /// 금액과 통화는 서버 값이고, 기호·구분자·표시 순서만 선택 언어에 맞춘다.
    static func currencyLabel(_ amount: Int, currency: String = "KRW") -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currency
        formatter.locale = Locale(identifier: LocaleStore.preferred)
        if currency == "KRW" || currency == "JPY" {
            formatter.minimumFractionDigits = 0
            formatter.maximumFractionDigits = 0
        }
        return formatter.string(from: NSNumber(value: amount)) ?? "\(currency) \(amount)"
    }

    /// 현재 서버 가격표는 KRW다. 해외 가격이 열리면 호출부가 서버 currency를 넘긴다.
    static func wonLabel(_ key: String) -> String {
        currencyLabel(value(key))
    }

    static func refresh() async {
        await RemoteConfig.refresh()
    }
}

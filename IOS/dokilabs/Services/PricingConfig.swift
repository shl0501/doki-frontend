import Foundation

/// 크레딧 비용·구독가 등 가격 값. 서버 app_config 의 `price.*` 키가 원본이다.
///
/// 앱 시작 시 refresh() 로 한 번 채워지고, 화면들은 동기로 읽는다.
/// 서버에 못 닿거나 키가 없으면 0 — 가격을 앱에 박아 두지 않는다는 원칙이라,
/// 값이 없는 상태(0)가 기본값이다.
enum PricingConfig {
    private static let cacheKey = "dokilabs.pricing"

    /// 시작 시 한 번만 쓰이고 이후 읽기 전용이라 잠금 없이 둔다.
    nonisolated(unsafe) private static var values: [String: Int] =
        (UserDefaults.standard.dictionary(forKey: cacheKey) as? [String: Int]) ?? [:]

    static func value(_ key: String) -> Int {
        values[key] ?? 0
    }

    /// "₩5,900" 꼴. 0 이면 "₩0" 으로 나온다 — 가격이 정해지기 전의 표시다.
    static func wonLabel(_ key: String) -> String {
        "₩\(value(key).formatted())"
    }

    static func refresh() async {
        let config = await SystemAPI.config()
        var parsed: [String: Int] = [:]
        for (key, raw) in config where key.hasPrefix("price.") {
            parsed[String(key.dropFirst("price.".count))] = Int(raw) ?? 0
        }
        guard !parsed.isEmpty else { return }
        values = parsed
        UserDefaults.standard.set(parsed, forKey: cacheKey)
    }
}

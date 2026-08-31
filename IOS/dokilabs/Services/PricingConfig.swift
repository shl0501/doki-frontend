import Foundation

/// 크레딧 비용·구독가 등 가격 값. RemoteConfig(app_config)의 `price.*` 키를 읽는다.
///
/// 값이 없으면 0 — 가격을 앱에 박아 두지 않는다는 원칙이라, 정해지기 전의
/// 기본값이 0 이다.
enum PricingConfig {
    static func value(_ key: String) -> Int {
        RemoteConfig.int("price.\(key)")
    }

    /// "₩5,900" 꼴. 0 이면 "₩0" 으로 나온다 — 가격이 정해지기 전의 표시다.
    static func wonLabel(_ key: String) -> String {
        "₩\(value(key).formatted())"
    }

    static func refresh() async {
        await RemoteConfig.refresh()
    }
}

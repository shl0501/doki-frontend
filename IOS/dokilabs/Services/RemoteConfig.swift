import Foundation

/// 서버 app_config 전체를 들고 있는 운영 설정 저장소.
///
/// 가격(price.*)·게임 규칙(game.*)·문구(copy.*)·앱 정책(app.*)처럼
/// **앱 심사 없이 바꿔야 하는 값**이 전부 여기로 들어온다. 앱 시작 시 한 번
/// 받아 UserDefaults 에 캐시하므로, 서버에 못 닿아도 마지막 값으로 돈다.
enum RemoteConfig {
    private static let cacheKey = "dokilabs.remoteConfig"

    /// 시작 시 한 번만 쓰이고 이후 읽기 전용이라 잠금 없이 둔다.
    nonisolated(unsafe) private static var values: [String: String] =
        (UserDefaults.standard.dictionary(forKey: cacheKey) as? [String: String]) ?? [:]

    /// 게임 규칙처럼 0 이 말이 안 되는 값은 fallback 을 넣어 부른다.
    static func int(_ key: String, fallback: Int = 0) -> Int {
        guard let raw = values[key], let value = Int(raw) else { return fallback }
        return value
    }

    static func string(_ key: String, fallback: String = "") -> String {
        let value = values[key] ?? ""
        return value.isEmpty ? fallback : value
    }

    /// "true"/"false"(대소문자·1/0 허용). 알아볼 수 없는 값이면 fallback.
    static func bool(_ key: String, fallback: Bool) -> Bool {
        guard let raw = values[key]?.trimmingCharacters(in: .whitespaces).lowercased() else { return fallback }
        switch raw {
        case "true", "1", "yes": return true
        case "false", "0", "no": return false
        default: return fallback
        }
    }

    /// "2,5,8" 꼴의 정수 목록. 비었거나 하나도 못 읽으면 fallback.
    static func intList(_ key: String, fallback: [Int]) -> [Int] {
        guard let raw = values[key] else { return fallback }
        let list = raw.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        return list.isEmpty ? fallback : list
    }

    /// JSON 문자열 값을 디코딩한다. 없거나 깨졌으면 nil — 부르는 쪽이 지금 상수로 돈다.
    static func json<T: Decodable>(_ key: String, as type: T.Type) -> T? {
        guard let raw = values[key], !raw.isEmpty, let data = raw.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    static func refresh() async {
        let config = await SystemAPI.config()
        guard !config.isEmpty else { return }
        values = config
        UserDefaults.standard.set(config, forKey: cacheKey)
    }
}

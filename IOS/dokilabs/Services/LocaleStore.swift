import Foundation

/// 앱 언어 선택값. 번역 리소스는 String Catalog가 읽고, 이 값은 다음 실행에도 유지된다.
enum LocaleStore {
    static let key = "dokilabs.preferredLocale"
    static let supported = ["ko-KR", "en-US", "ja-JP", "hi-IN"]

    static var preferred: String {
        get {
            if let saved = UserDefaults.standard.string(forKey: key), supported.contains(saved) { return saved }
            switch Locale.current.language.languageCode?.identifier {
            case "ko": return "ko-KR"
            case "ja": return "ja-JP"
            case "hi": return "hi-IN"
            default: return "en-US"
            }
        }
        set {
            guard supported.contains(newValue) else { return }
            UserDefaults.standard.set(newValue, forKey: key)
        }
    }

    /// Interpolated labels also use the app's selected language, rather than the OS language.
    static func text(_ key: String, locale: String = preferred) -> String {
        let language = locale.split(separator: "-").first.map(String.init) ?? "en"
        guard let path = Bundle.main.path(forResource: language, ofType: "lproj"),
              let bundle = Bundle(path: path) else { return key }
        return bundle.localizedString(forKey: key, value: key, table: "Localizable")
    }

    /// 서버에 선택값이 있으면 이 기기에 적용하고, 없으면 현재 선택값을 서버에 처음 기록한다.
    static func syncWithServer() async {
        guard TokenStore.accessToken != nil, !TokenStore.isGuest else { return }
        guard let me = try? await MemberAPI.me() else { return }
        if let serverLocale = me.preferredLocale, supported.contains(serverLocale) {
            await MainActor.run { preferred = serverLocale }
        } else {
            try? await MemberAPI.updatePreferences(preferredLocale: preferred)
        }
    }
}

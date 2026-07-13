import Foundation

enum AppConfig {
    static var googleIOSClientID: String {
        string(for: "GIDClientID")
    }

    static var apiBaseURL: URL {
        guard let url = URL(string: string(for: "APIBaseURL")) else {
            preconditionFailure("APIBaseURL is invalid")
        }
        return url
    }

    /// 카카오 네이티브 앱 키. 미설정이면 nil (앱은 정상 실행되고 카카오 로그인만 비활성).
    static var kakaoNativeAppKey: String? {
        optionalString(for: "KakaoNativeAppKey")
    }

    private static func optionalString(for key: String) -> String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String else {
            return nil
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("$(") else {
            return nil
        }
        return trimmed
    }

    private static func string(for key: String) -> String {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String else {
            preconditionFailure("\(key) is missing from Info.plist")
        }

        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("$(") else {
            preconditionFailure("\(key) is not configured. Copy Config/Secrets.xcconfig.example to Secrets.xcconfig")
        }

        return trimmed
    }
}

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

    /// WebRTC 게이트웨이. 음성이 이쪽으로 흘러온다.
    ///
    /// Info.plist 에 없으면 개발 기본값으로 떨어진다 — 시뮬레이터는 맥의 localhost 에
    /// 닿지만 실기기는 안 닿으므로, 기기로 볼 때는 맥의 LAN 주소를 Secrets.xcconfig 에 넣는다.
    static var gatewayBaseURL: URL {
        url(for: "GatewayBaseURL", fallback: "http://127.0.0.1:8090")
    }

    /// 음성 다리. 세션 등록과 "말해라"가 이쪽으로 간다.
    static var audioBridgeBaseURL: URL {
        url(for: "AudioBridgeBaseURL", fallback: "http://127.0.0.1:8099")
    }

    private static func url(for key: String, fallback: String) -> URL {
        guard let raw = optionalString(for: key), let parsed = URL(string: raw) else {
            return URL(string: fallback)!
        }
        return parsed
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

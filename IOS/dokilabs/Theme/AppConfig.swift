import Foundation

enum AppConfig {
    /// 인앱 결제가 붙었는가.
    ///
    /// 지금은 `false` — 플랜·크레딧 충전·모닝콜 요금은 화면만 있고 StoreKit 구매가 없다.
    /// 값이 붙은 버튼이 실제로 결제되지 않으면 App Review 에서 2.1(동작하지 않는 기능)과
    /// 3.1.1(IAP 외 디지털 상품 판매)로 걸린다. StoreKit 구매를 붙이는 날 `true` 로 바꾸면
    /// 가격 표시와 진입점이 한꺼번에 돌아온다.
    ///
    /// 크레딧 충전은 StoreKit 2 가 붙어 `creditPurchaseEnabled` 로 따로 연다. 이 값은
    /// **아직 IAP 가 없는** 플랜(구독)·모닝콜 월 요금·무료 크레딧 받기를 가린다.
    static let paymentsEnabled = false

    /// 이 빌드에 StoreKit 크레딧 충전이 들어 있는가.
    static let creditPurchaseBuildEnabled = true

    /// 크레딧 충전(소모성 IAP)을 지금 열어도 되는가.
    ///
    /// 빌드에 들어 있고 **서버 원격 스위치 `payment.iap_enabled` 가 켜졌을 때만** 연다.
    /// 심사 재제출 없이 켜고 끄려고 원격 값과 AND 로 묶었다. 서버 값을 못 받았으면
    /// 마지막 캐시 → 꺼짐 순으로 떨어진다(fail closed).
    static var creditPurchaseEnabled: Bool {
        creditPurchaseBuildEnabled && RemoteConfig.bool("payment.iap_enabled", fallback: false)
    }

    /// Google 로그인의 iOS 클라이언트 ID.
    ///
    /// 개발 빌드에서 xcconfig 가 빠져도 앱 전체가 시작 단계에서 죽지 않도록 optional 로
    /// 읽는다. 실제 로그인 시점에는 GoogleAuthService 가 사용자에게 설정 오류를 알린다.
    static var googleIOSClientID: String? {
        optionalString(for: "GIDClientID")
    }

    static var apiBaseURL: URL {
        guard let url = URL(string: string(for: "APIBaseURL")) else {
            preconditionFailure("APIBaseURL is invalid")
        }
        return url
    }

    /// 웹 서비스 주소. 앱에 없는 화면(본인인증)을 브라우저로 넘길 때 쓴다.
    ///
    /// Info.plist 에 `WebBaseURL` 이 없으면 **API 와 같은 호스트**로 본다 — 운영은 둘 다
    /// dev.dokilabs.com 이다. 로컬 개발에서는 API 포트가 붙어 틀리지만, 거기서 본인인증을
    /// 할 일은 없다.
    static var webBaseURL: URL {
        if let raw = optionalString(for: "WebBaseURL"), let parsed = URL(string: raw) { return parsed }
        var parts = URLComponents(url: apiBaseURL, resolvingAgainstBaseURL: false)
        parts?.path = ""
        parts?.query = nil
        return parts?.url ?? apiBaseURL
    }

    /// WebRTC 게이트웨이. 음성이 이쪽으로 흘러온다.
    ///
    /// Info.plist 에 없으면 개발 기본값으로 떨어진다 — 시뮬레이터는 맥의 localhost 에
    /// 닿지만 실기기는 안 닿으므로, 기기로 볼 때는 맥의 LAN 주소를 Secrets.xcconfig 에 넣는다.
    static var gatewayBaseURL: URL {
        url(for: "GatewayBaseURL", fallback: sameHostAsAPI(port: 8090))
    }


    /// 게이트웨이·다리 주소를 따로 안 적었으면 **API 와 같은 호스트**로 본다.
    ///
    /// 셋 다 같은 맥에서 도는 게 개발 환경의 기본인데 주소를 세 군데 적게 해 두면
    /// 하나만 고치고 나머지를 잊는다. 시뮬레이터에서는 셋 다 127.0.0.1 이라 티가 안 나고,
    /// 실기기로 옮기는 순간 음성과 로그만 조용히 안 붙는다 — 찾기 어려운 쪽으로 고장난다.
    private static func sameHostAsAPI(port: Int) -> String {
        guard let raw = optionalString(for: "APIBaseURL"),
              let host = URL(string: raw)?.host
        else { return "http://127.0.0.1:\(port)" }
        return "http://\(host):\(port)"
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

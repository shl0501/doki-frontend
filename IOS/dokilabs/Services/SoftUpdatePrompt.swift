import Combine
import Foundation
import UIKit

/// 버전 문자열 비교. "1.2.3" 꼴을 자리별 숫자로 비교하고, 없는 자리는 0 으로 본다("1.1" == "1.1.0").
enum AppVersion {
    static func compare(_ version: String, isOlderThan other: String) -> Bool {
        let a = parts(version)
        let b = parts(other)
        for index in 0..<max(a.count, b.count) {
            let lhs = index < a.count ? a[index] : 0
            let rhs = index < b.count ? b[index] : 0
            if lhs != rhs { return lhs < rhs }
        }
        return false
    }

    /// `app.latest_version.ios` 와 견줄 설치 버전.
    ///
    /// 형식은 둘 중 하나다.
    /// - 마케팅 버전만: `"1.1"` → CFBundleShortVersionString(MARKETING_VERSION) 과 비교.
    /// - 마케팅 버전 + 빌드 번호: `"1.1.41"` → 서버 값이 마케팅 버전보다 **한 자리 더 길면**
    ///   마지막 자리를 빌드 번호(CFBundleVersion = CURRENT_PROJECT_VERSION)로 보고
    ///   설치 버전도 `"1.1.36"` 처럼 빌드를 붙여 비교한다. 같은 1.1 안의 빌드끼리도 안내할 수 있다.
    static func installed(marketing: String, build: String, comparedWith latest: String) -> String {
        let marketingCount = parts(marketing).count
        let latestCount = parts(latest).count
        guard latestCount == marketingCount + 1, !build.isEmpty else { return marketing }
        return "\(marketing).\(build)"
    }

    private static func parts(_ version: String) -> [Int] {
        version.trimmingCharacters(in: .whitespaces)
            .split(separator: ".")
            .map { Int($0) ?? 0 }
    }
}

/// 새 버전이 있을 때 "새 버전이 있어요" 를 한 번 묻는다(닫을 수 있는 안내).
///
/// 서버 설정
/// - `app.latest_version.ios`: 최신 버전. **iOS 를 내보낼 때마다 올린다.** 비었거나 "0" 이면 묻지 않는다.
/// - `app.update_message.ios`: 안내 본문(선택). 없으면 앱에 든 번역 문구.
///
/// 최소 버전(`app.min_version[.ios]`)보다 낮으면 `ForceUpdateView` 가 막으므로 여기서는 묻지 않는다.
/// [나중에] 를 누르면 그 latest_version 은 다시 묻지 않는다 — 서버가 더 새 값을 올리면 다시 묻는다.
enum SoftUpdatePolicy {
    static let dismissedKey = "dokilabs.softUpdate.dismissedVersion"
    static let appStoreURL = URL(string: "itms-apps://apps.apple.com/app/id6804397157")!
    static let appStoreWebURL = URL(string: "https://apps.apple.com/app/id6804397157")!

    /// 물어볼 latest_version 을 돌려준다. 묻지 않으면 nil.
    static func versionToPrompt(
        marketing: String,
        build: String,
        latest rawLatest: String,
        minimum rawMinimum: String,
        dismissed: String?
    ) -> String? {
        let latest = rawLatest.trimmingCharacters(in: .whitespaces)
        guard !latest.isEmpty, latest != "0", !marketing.isEmpty else { return nil }
        // 최소 버전 아래는 강제 업데이트 화면 몫이다(같은 규칙: 마케팅 버전끼리 비교).
        let minimum = rawMinimum.trimmingCharacters(in: .whitespaces)
        if !minimum.isEmpty, minimum != "0", AppVersion.compare(marketing, isOlderThan: minimum) { return nil }
        let installed = AppVersion.installed(marketing: marketing, build: build, comparedWith: latest)
        guard AppVersion.compare(installed, isOlderThan: latest) else { return nil }
        if dismissed == latest { return nil }
        return latest
    }

    /// App Store 앱으로, 안 열리면 웹 App Store 로.
    @MainActor
    static func openStore() {
        UIApplication.shared.open(appStoreURL) { opened in
            if !opened { UIApplication.shared.open(appStoreWebURL) }
        }
    }
}

/// 앱 시작·포그라운드 때 [evaluate] 로 판정하고, 통화가 아닌 화면(ContentView)이 알림을 띄운다.
@MainActor
final class SoftUpdatePrompt: ObservableObject {
    static let shared = SoftUpdatePrompt()

    /// 물어볼 최신 버전. nil 이면 띄울 것이 없다.
    @Published private(set) var pendingVersion: String?

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// 서버 문구가 있으면 그것, 없으면 번역 문구.
    var message: String {
        let custom = RemoteConfig.string("app.update_message.ios").trimmingCharacters(in: .whitespacesAndNewlines)
        return custom.isEmpty ? LocaleStore.text("더 좋아진 새 버전을 App Store에서 받아 보세요.") : custom
    }

    func evaluate(
        latest: String = RemoteConfig.string("app.latest_version.ios"),
        minimum: String = RemoteConfig.string("app.min_version.ios", fallback: RemoteConfig.string("app.min_version")),
        marketing: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
        build: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
    ) {
        pendingVersion = SoftUpdatePolicy.versionToPrompt(
            marketing: marketing,
            build: build,
            latest: latest,
            minimum: minimum,
            dismissed: defaults.string(forKey: SoftUpdatePolicy.dismissedKey)
        )
    }

    /// [나중에] — 이 latest_version 은 다시 묻지 않는다.
    func dismiss() {
        if let pendingVersion { defaults.set(pendingVersion, forKey: SoftUpdatePolicy.dismissedKey) }
        pendingVersion = nil
    }

    /// [업데이트] — App Store 로 보낸다. 돌아와서 아직 구버전이면 다음 시작·포그라운드에 다시 묻는다.
    func update() {
        pendingVersion = nil
        SoftUpdatePolicy.openStore()
    }
}

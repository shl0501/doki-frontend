import FirebaseCrashlytics
import Foundation

/// 앱 안에서 벌어진 일을 남긴다.
///
/// 두 곳에 함께 쓴다.
///
/// - **Crashlytics** — 크래시가 났을 때 리포트에 직전 로그가 같이 붙는다. 실기기나
///   TestFlight 처럼 Xcode 콘솔을 못 보는 상황에서 "어디까지 갔는지"를 아는 유일한 길이다.
/// - **오디오 다리** — 개발 중 서버 로그에서 앱 흐름을 실시간으로 같이 보려고 남긴다.
///   로컬에서만 닿으므로 실기기·배포 빌드에서는 조용히 실패한다(그래도 무해하다).
///
/// 진단용이라 어느 쪽이 실패해도 앱 동작에는 영향이 없다.
enum AppTrace {
    static func send(_ step: String) {
        Crashlytics.crashlytics().log(step)

        Task {
            var req = URLRequest(url: AppConfig.audioBridgeBaseURL.appending(path: "/trace"))
            req.httpMethod = "POST"
            req.timeoutInterval = 5
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: ["step": step])
            _ = try? await URLSession.shared.data(for: req)
        }
    }

    /// 지금 무엇을 하는 중인지 표시해 둔다. 크래시 리포트에 그대로 붙어,
    /// 어느 캐릭터·어느 단계에서 터졌는지를 로그를 뒤지지 않고 바로 알 수 있다.
    static func setContext(_ key: String, _ value: String) {
        Crashlytics.crashlytics().setCustomValue(value, forKey: key)
    }

    /// 삼켜 버린 오류를 기록한다. `try?` 로 조용히 넘긴 실패는 아무 데도 안 남아,
    /// 사용자가 "안 된다"고 할 때 근거가 없다.
    static func record(_ error: Error, context: String) {
        Crashlytics.crashlytics().log("실패: \(context) — \(error.localizedDescription)")
        Crashlytics.crashlytics().record(error: error)
    }
}

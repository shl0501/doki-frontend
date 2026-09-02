import FirebaseCrashlytics
import Foundation

/// 앱 안에서 벌어진 일을 남긴다.
///
/// 두 곳에 함께 쓴다.
///
/// - **Crashlytics** — 크래시가 났을 때 리포트에 직전 로그가 같이 붙는다. 실기기나
///   TestFlight 처럼 Xcode 콘솔을 못 보는 상황에서 "어디까지 갔는지"를 아는 유일한 길이다.
/// 예전에는 오디오 다리로도 한 줄씩 보내 서버 로그에서 같이 봤는데, 그 다리를
/// 걷어내면서 크래시 리포트에만 남긴다.
enum AppTrace {
    static func send(_ step: String) {
        Crashlytics.crashlytics().log(step)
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

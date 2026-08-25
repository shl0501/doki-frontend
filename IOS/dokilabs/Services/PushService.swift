import FirebaseCore
import FirebaseMessaging
import UIKit
import UserNotifications

/// FCM 푸시 배선. 하는 일은 넷이다 — Firebase 초기화, 알림 권한·APNs 등록,
/// FCM 토큰 확보, 그 토큰을 서버에 등록.
final class PushService: NSObject {
    static let shared = PushService()

    /// 마지막으로 Firebase 가 준 토큰. 로그인이 늦게 끝나 등록을 못 했을 때
    /// `PushTokenAPI.resend()` 가 이걸 집어 다시 올린다.
    private(set) var currentToken: String?

    /// 앱 시작 시 한 번. GoogleService-Info.plist 가 번들에 있어야 한다 —
    /// 없으면 configure() 가 즉시 죽으므로, 파일이 없는 빌드에서는 조용히 건너뛴다.
    func start() {
        guard Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else {
            print("[push] GoogleService-Info.plist 없음 — 푸시 비활성")
            return
        }
        FirebaseApp.configure()
        Messaging.messaging().delegate = self
        UNUserNotificationCenter.current().delegate = self

        Task {
            let granted = (try? await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            guard granted else { return }
            await MainActor.run { UIApplication.shared.registerForRemoteNotifications() }
        }
    }

    /// AppDelegate 훅이 없는 SwiftUI 앱이라, APNs 토큰은 dokilabsApp 의
    /// UIApplicationDelegateAdaptor 가 받아 이쪽으로 넘긴다.
    func setAPNSToken(_ token: Data) {
        Messaging.messaging().apnsToken = token
    }
}

extension PushService: MessagingDelegate {
    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard let fcmToken else { return }
        currentToken = fcmToken
        Task { await PushTokenAPI.register(fcmToken) }
    }
}

extension PushService: UNUserNotificationCenterDelegate {
    /// 앱이 떠 있는 동안 온 알림도 배너로 보여 준다.
    /// 기본값은 '앱이 떠 있으면 숨김'이라, 이게 없으면 테스트가 안 된 줄 안다.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

/// SwiftUI 앱에 APNs 콜백을 이어 주는 최소한의 델리게이트.
final class PushAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        PushService.shared.setAPNSToken(deviceToken)
    }
}

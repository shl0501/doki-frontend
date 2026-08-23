import FirebaseCore
import FirebaseMessaging
import UIKit
import UserNotifications

/// FCM 푸시 배선. 지금 하는 일은 세 가지다 —
/// Firebase 초기화, 알림 권한·APNs 등록, FCM 토큰 확보.
///
/// 토큰을 서버로 보내는 일은 아직 없다. 백엔드에 저장할 곳이 생기면
/// `didReceiveRegistrationToken` 에서 올리면 된다. 그전까지는 로그로 남겨
/// Firebase 콘솔의 '테스트 메시지'로 기기까지 오는지 확인할 수 있게 한다.
final class PushService: NSObject {
    static let shared = PushService()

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
        // 서버 저장 엔드포인트가 생기면 여기서 올린다 (POST /api/v1/me/push-token).
        print("[push] FCM token: \(fcmToken)")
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

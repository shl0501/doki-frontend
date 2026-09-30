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
        UNUserNotificationCenter.current().setNotificationCategories([
            UNNotificationCategory(identifier: "MORNING_CALL", actions: [
                UNNotificationAction(identifier: "MORNING_CALL_OPEN", title: "모닝콜 열기", options: [.foreground]),
                UNNotificationAction(identifier: "MORNING_CALL_DECLINE", title: "거절", options: []),
            ], intentIdentifiers: [], options: [])
        ])

        // 여기서 권한 팝업을 띄우지 않는다 — 로그인 화면부터 다짜고짜 물으면
        // 거부율만 오른다. 이미 허용된 기기만 조용히 APNs 등록을 잇는다.
        // 팝업은 requestPermissionIfNeeded() 가 앱 진입 후에 띄운다.
        Task {
            let status = await UNUserNotificationCenter.current()
                .notificationSettings().authorizationStatus
            if status == .authorized || status == .provisional {
                await MainActor.run { UIApplication.shared.registerForRemoteNotifications() }
            }
        }
    }

    /// 아직 한 번도 안 물었으면 권한 팝업을 띄운다. 앱에 실제로 들어온 뒤에 부른다.
    /// 이미 허용/거부된 상태면 아무 일도 하지 않는다 — OS 는 재질문을 허용하지 않는다.
    func requestPermissionIfNeeded() {
        Task {
            let center = UNUserNotificationCenter.current()
            guard await center.notificationSettings().authorizationStatus == .notDetermined else { return }
            let granted = (try? await center
                .requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            guard granted else { return }
            await MainActor.run { UIApplication.shared.registerForRemoteNotifications() }
        }
    }

    @MainActor
    func registerForNotifications() {
        guard FirebaseApp.app() != nil else { return }
        UIApplication.shared.registerForRemoteNotifications()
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
        if let call = MorningCallNotification(userInfo: notification.request.content.userInfo) {
            try? await MorningCallAPI.acknowledge(call.id)
        } else if notification.request.content.userInfo["type"] as? String == "morning_call" {
            return []
        }
        return [.banner, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let call = MorningCallNotification(userInfo: response.notification.request.content.userInfo) else { return }
        if response.actionIdentifier == "MORNING_CALL_DECLINE" {
            try? await MorningCallAPI.decline(call.id)
        } else if response.actionIdentifier != UNNotificationDismissActionIdentifier {
            await MorningCallInbox.shared.open(call)
        }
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

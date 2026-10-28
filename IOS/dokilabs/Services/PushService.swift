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

    /// 지금 쓸 수 있는 FCM 토큰. 백그라운드 깨움 직후엔 위임 콜백보다 먼저 필요할 수 있어
    /// Firebase 가 보관한 값으로 대신한다.
    var latestToken: String? {
        if let currentToken { return currentToken }
        guard FirebaseApp.app() != nil else { return nil }
        return Messaging.messaging().fcmToken
    }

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
                UNNotificationAction(identifier: "MORNING_CALL_OPEN", title: LocaleStore.text("모닝콜 열기"), options: [.foreground]),
                UNNotificationAction(identifier: "MORNING_CALL_DECLINE", title: LocaleStore.text("거절"), options: []),
            ], intentIdentifiers: [], options: []),
            // 부재중 모닝콜. 누르면 앱만 연다 — 회차가 끝나 받을 수 없다.
            UNNotificationCategory(identifier: "MORNING_CALL_MISSED", actions: [], intentIdentifiers: [], options: [])
        ])

        // 여기서 권한 팝업을 띄우지 않는다 — 로그인 화면부터 다짜고짜 물으면
        // 거부율만 오른다. 이미 허용된 기기만 조용히 APNs 등록을 잇는다.
        // 팝업은 알림 기능을 켜려는 명시적 조작에서만 요청한다.
        Task {
            let status = await UNUserNotificationCenter.current()
                .notificationSettings().authorizationStatus
            if status == .authorized || status == .provisional {
                await MainActor.run { UIApplication.shared.registerForRemoteNotifications() }
            }
        }
    }

    /// 알림 설정에서 사용자가 켜기를 선택했을 때만 호출한다.
    /// 이미 결정된 권한은 다시 요청하지 않고 현재 상태를 돌려준다.
    @MainActor
    func requestPermissionIfNeeded() async -> UNAuthorizationStatus {
        let center = UNUserNotificationCenter.current()
        if await center.notificationSettings().authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        }
        let status = await center.notificationSettings().authorizationStatus
        await NotificationPermissionAPI.report(force: true)
        if status == .authorized || status == .provisional || status == .ephemeral {
            registerForNotifications()
        }
        return status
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
        if let missed = MorningCallMissed(userInfo: notification.request.content.userInfo) {
            await Self.handleMissed(missed)
            // 서버가 소리 없이 보낸다. 배너만 보여 준다.
            return [.banner, .list]
        }
        if let call = MorningCallNotification(userInfo: notification.request.content.userInfo) {
            try? await MorningCallAPI.acknowledge(call.id)
            // 기기 알람이 같은 모닝콜로 이미 울리고 있다. 푸시 소리를 겹치지 않고 수신 화면을 바로 연다.
            let opened = await MainActor.run {
                MorningCallInbox.shared.receiveWhileActive(call, alarmMirrored: MorningCallAlarms.hasAlarm(characterID: call.characterID))
            }
            if opened { return [.list] }
        } else if let type = notification.request.content.userInfo["type"] as? String,
                  type == "morning_call" || type == "morning_call_sync" {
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

extension PushService {
    /// 받지 못하고 만료된 회차. 아직 울리는 기기 알람을 멈추고 떠 있는 수신 화면을 닫는다.
    @MainActor
    static func handleMissed(_ missed: MorningCallMissed) {
        MorningCallAlarms.stopAlerting(characterID: missed.characterID)
        MorningCallInbox.shared.missed(missed)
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

    /// 다른 기기에서 모닝콜 일정을 바꾸면 서버가 조용한 푸시(content-available)를 보낸다.
    /// 깨어난 김에 서버 목록으로 기기 알람을 다시 맞춘다. iOS 가 깨워 줄지는 보장되지 않는다
    /// (저전력 모드·앱 강제 종료·시스템 예산) — 못 깨면 다음에 앱을 열 때 맞춘다.
    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any]
    ) async -> UIBackgroundFetchResult {
        // 부재중 푸시도 content-available 로 앱을 깨운다. 잠금 화면에서 아직 울리는 알람을 멈춘다.
        if let missed = MorningCallMissed(userInfo: userInfo) {
            await PushService.handleMissed(missed)
            return .newData
        }
        guard userInfo["type"] as? String == "morning_call_sync" else { return .noData }
        await MorningCallStore.shared.refresh()
        return .newData
    }
}

import Foundation
import UserNotifications

/// 알림 권한 및 이전 버전의 기기 전용 예약 정리. 새 예약은 서버가 발송한다.
enum MorningCallNotifier {
    /// 캐릭터마다 예약 하나. 해지·시각 변경 때 이 id 로 찾아 지운다.
    private static func identifier(for characterID: String) -> String {
        "morningCall.\(characterID)"
    }

    /// 알림 권한을 청한다. 이미 정해진 뒤라면 그 답을 그대로 돌려준다.
    ///
    /// 거부당하면 예약을 걸어도 화면에 뜨지 않는다. 호출부는 이 값을 보고
    /// "설정에서 켜야 한다"고 알려 줘야 한다 — 조용히 실패하면 사용자는
    /// 돈만 내고 전화가 안 온다고 느낀다.
    static func requestAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()

        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .denied:
            return false
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        @unknown default:
            return false
        }
    }

    /// 서버 예약으로 전환할 때 과거 기기 전용 반복 알림을 모두 해제한다.
    static func cancelLegacySchedules() async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(withIdentifiers: pending
            .filter { $0.identifier.hasPrefix("morningCall.") }.map(\.identifier))
    }

    static func cancel(characterID: String) {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [identifier(for: characterID)])
    }

    static func cancel(characterIDs: [String]) {
        guard !characterIDs.isEmpty else { return }
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: characterIDs.map(identifier(for:)))
    }
}

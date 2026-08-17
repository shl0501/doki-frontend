import Foundation
import UserNotifications

/// 모닝콜을 기기에 예약한다.
///
/// 서버도 스케줄러도 쓰지 않는다. iOS 에 "매일 몇 시, 반복"을 한 번 등록해 두면 그 뒤로는
/// 앱 코드가 전혀 돌지 않아도 iOS 가 매일 띄운다 — 앱이 꺼져 있어도, 재부팅해도, 비행기
/// 모드여도 울린다. 기기 시계를 쓰므로 해외에 나가도 그 지역 7시에 맞는다.
///
/// 한계는 문구가 앱에 박힌다는 것이다. 서버가 그날의 대사를 내려주게 되면 그때는
/// 이 예약 대신 푸시로 갈아탄다(권한 요청과 수신 처리는 그대로 쓴다).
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

    /// `characterID` 의 모닝콜을 매일 `schedule` 시각에 울리도록 예약한다.
    /// 같은 id 로 다시 부르면 예전 예약을 덮어쓴다(시각 변경이 곧 재등록이다).
    static func schedule(characterID: String, name: String, at schedule: MorningCallSchedule) {
        let content = UNMutableNotificationContent()
        // 보낸 사람이 캐릭터로 읽히게 이름을 제목에 둔다. 앱 이름이 아니라 사람이 건 느낌.
        content.title = name
        // 서버가 대사를 내려주면 이 줄만 그 값으로 바꾸면 된다.
        content.body = "좋은 아침! 잘 잤어? 🌅"
        content.sound = .default
        // 집중 모드를 뚫는다. 모닝콜이 방해금지에 막히면 존재 이유가 없다.
        // (Time Sensitive Notifications 엔타이틀먼트가 없으면 조용히 일반 알림으로 내려간다.)
        content.interruptionLevel = .timeSensitive

        var when = DateComponents()
        when.hour = schedule.hour
        when.minute = schedule.minute

        let request = UNNotificationRequest(
            identifier: identifier(for: characterID),
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: true)
        )
        UNUserNotificationCenter.current().add(request)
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

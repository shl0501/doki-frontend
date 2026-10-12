import Combine
import Foundation
import UserNotifications

@MainActor
final class MorningCallInbox: ObservableObject {
    static let shared = MorningCallInbox()
    @Published var pending: MorningCallNotification?
    /// 알람에서 이미 '받기'를 눌렀다. 수신 화면에서 한 번 더 누르게 하지 않고 바로 수락한다 —
    /// 잠금 해제에 시간이 들어 받을 수 있는 30초가 짧다.
    @Published var answerOnOpen = false
    private var handled: Set<Int> = []

    func open(_ notification: MorningCallNotification) {
        guard notification.expiresAt > Date(), !handled.contains(notification.id) else { return }
        // 진행 중인 통화 알림을 다른 회차로 교체하지 않는다.
        guard pending == nil || pending?.id == notification.id else { return }
        pending = notification
    }
    func dismiss(completed: Bool = false) {
        if completed, let id = pending?.id { handled.insert(id) }
        pending = nil
        answerOnOpen = false
    }
    func reset() { pending = nil; handled = []; awaiting = nil; awaitTask?.cancel() }

    /// 받지 못하고 만료된 회차. 떠 있는 수신 화면을 닫고, 알람 '받기'로 기다리던 것도 거둔다.
    func missed(_ missed: MorningCallMissed) {
        handled.insert(missed.id)
        if pending?.id == missed.id { pending = nil }
        if awaiting == missed.characterID { awaiting = nil; awaitTask?.cancel() }
    }

    /// 알람에서 '받기'를 누른 캐릭터. 그 캐릭터의 모닝콜 푸시가 오면 곧바로 수신 화면을 연다.
    private(set) var awaiting: Int?
    private var awaitTask: Task<Void, Never>?
    /// 알람은 기기 시계로, 푸시는 서버 작업자가 보낸다. 몇 초~수십 초 어긋날 수 있어 이만큼 기다린다.
    static let alarmAnswerWindow: Duration = .seconds(90)

    func awaitAlarmAnswer(characterID: Int) {
        awaiting = characterID
        awaitTask?.cancel()
        awaitTask = Task { [weak self] in
            let deadline = ContinuousClock.now + Self.alarmAnswerWindow
            while !Task.isCancelled, ContinuousClock.now < deadline {
                guard let self, self.awaiting == characterID else { return }
                if self.pending != nil { self.awaiting = nil; self.answerOnOpen = true; return }
                // 앱이 열리기 전에 이미 도착해 알림 센터에 쌓인 푸시를 찾는다.
                let delivered = await UNUserNotificationCenter.current().deliveredNotifications()
                if let match = delivered.first(where: {
                    MorningCallNotification(userInfo: $0.request.content.userInfo)?.characterID == characterID
                }), let call = MorningCallNotification(userInfo: match.request.content.userInfo) {
                    UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [match.request.identifier])
                    self.awaiting = nil
                    self.answerOnOpen = true
                    self.open(call)
                    return
                }
                try? await Task.sleep(for: .seconds(1))
            }
            if self?.awaiting == characterID { self?.awaiting = nil }
        }
    }

    /// 앱이 떠 있을 때 도착한 푸시. 알람에서 받기를 눌렀거나 알람이 울리는 중이면 바로 연다.
    /// 열었으면 true — 배너·소리를 다시 내지 않는다.
    func receiveWhileActive(_ call: MorningCallNotification, alarmMirrored: Bool) -> Bool {
        guard awaiting == call.characterID || alarmMirrored else { return false }
        awaiting = nil
        awaitTask?.cancel()
        open(call)
        return pending?.id == call.id
    }
}

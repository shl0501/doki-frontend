import Combine
import Foundation

@MainActor
final class MorningCallInbox: ObservableObject {
    static let shared = MorningCallInbox()
    @Published var pending: MorningCallNotification?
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
    }
    func reset() { pending = nil; handled = [] }
}

import Combine
import Foundation
import SwiftUI

/// 서버에 예약하는 무료 모닝콜. 알림을 받은 뒤 수락하면 통화를 시작한다.
enum MorningCall {
    /// 캐릭터 한 명당 월 구독료(원). 서버 app_config(price.morning_call_monthly)가 원본이다.
    static var monthlyPrice: Int { PricingConfig.value("morning_call_monthly") }

    /// 결제가 붙기 전까지는 값을 매기지 않는다 — 결제되지 않는 가격표는 심사에서 걸린다.
    static var priceLabel: String {
        guard AppConfig.paymentsEnabled else {
            return LocaleStore.preferred == "hi-IN" ? "मुफ़्त" : (LocaleStore.preferred.hasPrefix("ko") ? "무료" : "Free")
        }
        let amount = PricingConfig.currencyLabel(monthlyPrice)
        return LocaleStore.preferred == "hi-IN" ? "\(amount)/माह" : (LocaleStore.preferred.hasPrefix("ko") ? "월 \(amount)" : "\(amount)/month")
    }

    /// 기본 기상 시각. 처음 켜는 사람에게 시각부터 고르게 하면 그 자리에서 이탈한다.
    /// 흔한 값을 서버 설정(game.morning_call_default_hour)에서 받아 미리 넣어 둔다.
    static var defaultSchedule: MorningCallSchedule {
        MorningCallSchedule(hour: RemoteConfig.int("game.morning_call_default_hour", fallback: 7), minute: 0)
    }

    /// 여러 명을 구독했을 때 이번 달 청구액.
    static func monthlyTotalLabel(count: Int) -> String {
        guard AppConfig.paymentsEnabled else {
            return LocaleStore.preferred == "hi-IN" ? "मुफ़्त" : (LocaleStore.preferred.hasPrefix("ko") ? "무료" : "Free")
        }
        let amount = PricingConfig.currencyLabel(monthlyPrice * count)
        return LocaleStore.preferred == "hi-IN" ? "\(amount)/माह" : (LocaleStore.preferred.hasPrefix("ko") ? "월 \(amount)" : "\(amount)/month")
    }

    /// 새벽 하늘 톤. MY 탭의 멤버십 배너(보라)와 나란히 서므로 겹치지 않는 색을 골랐다.
    static let gradient = LinearGradient(
        colors: [
            Color(hue: 0.09, saturation: 0.70, brightness: 0.98),
            Color(hue: 0.02, saturation: 0.68, brightness: 0.88),
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    /// 헤더 아이콘·강조에 쓰는 단색.
    static let tint = Color(hue: 0.06, saturation: 0.75, brightness: 0.95)
}

/// 캐릭터 한 명의 기상 시각. 날짜 성분은 의미가 없어 시/분만 담는다.
struct MorningCallSchedule: Codable, Equatable {
    var hour: Int
    var minute: Int

    /// "오전 7:00" 처럼 읽는다.
    /// 24시간 표기(07:00)는 모닝콜이라는 말맛과 어긋나 오전/오후로 적는다.
    var label: String {
        let period = hour < 12 ? "오전" : "오후"
        let display = hour % 12 == 0 ? 12 : hour % 12
        return String(format: "%@ %d:%02d", period, display, minute)
    }

    /// 시/분만 채운 `Date`. `DatePicker` 가 요구해서 만든다.
    var asDate: Date {
        var parts = DateComponents()
        parts.hour = hour
        parts.minute = minute
        return Calendar.current.date(from: parts) ?? Date()
    }

    init(hour: Int, minute: Int) {
        self.hour = hour
        self.minute = minute
    }

    init(from date: Date) {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        hour = parts.hour ?? MorningCall.defaultSchedule.hour
        minute = parts.minute ?? MorningCall.defaultSchedule.minute
    }
}

/// 캐릭터별 모닝콜 구독을 담는다. 키가 있으면 구독 중이다.
///
/// 구독 여부와 기상 시각을 따로 두면 '껐는데 시각만 남은' 상태가 생겨
/// 다시 켤 때 무엇을 보여줄지가 애매해진다. 하나로 묶어 둘이 어긋날 수 없게 했다.
@MainActor
final class MorningCallStore: ObservableObject {
    static let shared = MorningCallStore()
    @Published private(set) var schedules: [String: MorningCallSchedule] = [:]
    @Published private(set) var notificationsDenied = false
    @Published private(set) var isSaving = false
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?
    @Published private(set) var deliveryWarning: String?
    @Published private(set) var migrationNotice: String?
    private var owner: Int?
    private var generation = 0

    func reset() {
        generation += 1
        owner = nil
        schedules = [:]
        isSaving = false
        isLoading = false
        errorMessage = nil
        deliveryWarning = nil
    }

    func refresh() async {
        let member = TokenStore.isGuest ? nil : TokenStore.member?.id
        if owner != member { reset(); owner = member }
        guard let member, !isLoading, !isSaving else { return }
        let current = generation
        isLoading = true
        defer { if generation == current { isLoading = false } }
        do {
            let rows = try await MorningCallAPI.list()
            guard generation == current, TokenStore.member?.id == member, !TokenStore.isGuest else { return }
            schedules = Dictionary(uniqueKeysWithValues: rows.filter(\.enabled).map {
                (String($0.character_id), MorningCallSchedule(hour: $0.hour, minute: $0.minute))
            })
            errorMessage = nil
            // 이전 버전의 기기 전용 예약은 계정 구분이 없었다. 서버 전환 후 중복 발송을 막는다.
            if let old = UserDefaults.standard.data(forKey: "morningCall.schedules"),
               let saved = try? JSONDecoder().decode([String: MorningCallSchedule].self, from: old),
               !saved.isEmpty {
                migrationNotice = "기기에만 저장된 이전 모닝콜은 종료했어요. 원하는 캐릭터의 모닝콜을 다시 신청해 주세요."
            }
            await MorningCallNotifier.cancelLegacySchedules()
        } catch {
            guard generation == current else { return }
            errorMessage = error.localizedDescription
        }
    }

    func isOn(_ id: String) -> Bool { schedules[id] != nil }
    func schedule(for id: String) -> MorningCallSchedule { schedules[id] ?? MorningCall.defaultSchedule }

    @discardableResult
    func subscribe(_ id: String, name: String, at schedule: MorningCallSchedule) async -> Bool {
        await mutate(id, schedule: schedule)
    }
    @discardableResult
    func unsubscribe(_ id: String) async -> Bool { await mutate(id, schedule: nil) }
    @discardableResult
    func setSchedule(_ schedule: MorningCallSchedule, name: String, for id: String) async -> Bool {
        guard isOn(id) else { return false }
        return await mutate(id, schedule: schedule)
    }
    private func mutate(_ id: String, schedule: MorningCallSchedule?) async -> Bool {
        guard !isSaving, !isLoading, let member = TokenStore.member?.id, !TokenStore.isGuest else { return false }
        if owner != member { reset(); owner = member }
        generation += 1
        let current = generation
        isSaving = true
        errorMessage = nil
        defer { if generation == current { isSaving = false } }
        do {
            if let schedule {
                let granted = await MorningCallNotifier.requestAuthorization()
                notificationsDenied = !granted
                if granted {
                    PushService.shared.registerForNotifications()
                    await PushTokenAPI.resend()
                }
                guard generation == current, TokenStore.member?.id == member, !TokenStore.isGuest else { return false }
                deliveryWarning = granted && !PushTokenAPI.isRegisteredForCurrentMember
                    ? "예약은 저장되지만 이 기기의 알림 등록이 아직 끝나지 않았어요. 잠시 후 앱을 다시 열어 주세요."
                    : nil
                let saved = try await MorningCallAPI.save(id, schedule: schedule)
                guard generation == current, TokenStore.member?.id == member, !TokenStore.isGuest else { return false }
                schedules[id] = MorningCallSchedule(hour: saved.hour, minute: saved.minute)
            } else {
                try await MorningCallAPI.remove(id)
                guard generation == current, TokenStore.member?.id == member, !TokenStore.isGuest else { return false }
                schedules.removeValue(forKey: id)
            }
            MorningCallNotifier.cancel(characterID: id)
            return true
        } catch {
            if generation == current { errorMessage = error.localizedDescription }
            return false
        }
    }
}

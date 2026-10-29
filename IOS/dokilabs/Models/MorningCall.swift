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
            return LocaleStore.preferred == "hi-IN" ? "मुफ़्त" : LocaleStore.preferred == "es-ES" ? "Gratis" : (LocaleStore.preferred.hasPrefix("ko") ? "무료" : "Free")
        }
        let amount = PricingConfig.currencyLabel(monthlyPrice)
        return LocaleStore.preferred == "hi-IN" ? "\(amount)/माह" : LocaleStore.preferred == "es-ES" ? "\(amount)/mes" : (LocaleStore.preferred.hasPrefix("ko") ? "월 \(amount)" : "\(amount)/month")
    }

    /// 기본 기상 시각. 처음 켜는 사람에게 시각부터 고르게 하면 그 자리에서 이탈한다.
    /// 흔한 값을 서버 설정(game.morning_call_default_hour)에서 받아 미리 넣어 둔다.
    static var defaultSchedule: MorningCallSchedule {
        MorningCallSchedule(hour: RemoteConfig.int("game.morning_call_default_hour", fallback: 7), minute: 0)
    }

    /// 여러 명을 구독했을 때 이번 달 청구액.
    static func monthlyTotalLabel(count: Int) -> String {
        guard AppConfig.paymentsEnabled else {
            return LocaleStore.preferred == "hi-IN" ? "मुफ़्त" : LocaleStore.preferred == "es-ES" ? "Gratis" : (LocaleStore.preferred.hasPrefix("ko") ? "무료" : "Free")
        }
        let amount = PricingConfig.currencyLabel(monthlyPrice * count)
        return LocaleStore.preferred == "hi-IN" ? "\(amount)/माह" : LocaleStore.preferred == "es-ES" ? "\(amount)/mes" : (LocaleStore.preferred.hasPrefix("ko") ? "월 \(amount)" : "\(amount)/month")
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

/// 캐릭터 한 명의 기상 시각과 반복 요일. 날짜 성분은 의미가 없어 시/분만 담는다.
struct MorningCallSchedule: Codable, Equatable {
    var hour: Int
    var minute: Int
    /// 반복 요일. 서버와 같은 번호를 쓴다 — 0 = 월요일 … 6 = 일요일. 비어 있으면 안 된다.
    var weekdays: [Int]

    static let everyDay = Array(0...6)
    /// 화면에 보이는 요일 글자. 앱 언어를 따른다.
    static var weekdaySymbols: [String] {
        switch String(LocaleStore.preferred.prefix(2)) {
        case "ko": return ["월", "화", "수", "목", "금", "토", "일"]
        case "ja": return ["月", "火", "水", "木", "金", "土", "日"]
        case "hi": return ["सोम", "मंगल", "बुध", "गुरु", "शुक्र", "शनि", "रवि"]
        case "es": return ["L", "M", "X", "J", "V", "S", "D"]
        default: return ["M", "T", "W", "T", "F", "S", "S"]
        }
    }

    /// "오전 7:00" 처럼 읽는다.
    /// 24시간 표기(07:00)는 모닝콜이라는 말맛과 어긋나 오전/오후로 적는다.
    var label: String {
        let am = hour < 12
        let display = hour % 12 == 0 ? 12 : hour % 12
        switch String(LocaleStore.preferred.prefix(2)) {
        case "ko": return String(format: "%@ %d:%02d", am ? "오전" : "오후", display, minute)
        case "ja": return String(format: "%@%d:%02d", am ? "午前" : "午後", display, minute)
        case "hi": return String(format: "%d:%02d %@", display, minute, am ? "पूर्वाह्न" : "अपराह्न")
        case "es": return String(format: "%d:%02d %@", display, minute, am ? "a. m." : "p. m.")
        default: return String(format: "%d:%02d %@", display, minute, am ? "AM" : "PM")
        }
    }

    /// "매일" · "평일" · "주말" · "월·수·금".
    var weekdaysLabel: String { Self.weekdaysLabel(weekdays) }

    /// 목록 한 줄에 쓰는 요약. "평일 오전 7:00".
    var summary: String { "\(weekdaysLabel) \(label)" }

    static func weekdaysLabel(_ days: [Int]) -> String {
        let set = Set(days.filter { (0...6).contains($0) })
        if set.count == 7 { return LocaleStore.text("매일") }
        if set == Set(0...4) { return LocaleStore.text("평일") }
        if set == [5, 6] { return LocaleStore.text("주말") }
        let names: [String]
        switch String(LocaleStore.preferred.prefix(2)) {
        case "en": names = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
        case "es": names = ["lun", "mar", "mié", "jue", "vie", "sáb", "dom"]
        default: names = weekdaySymbols
        }
        return set.sorted().map { names[$0] }.joined(separator: "·")
    }

    /// 요일 하나를 켜고 끈다. 마지막 남은 요일은 끄지 않는다 — 서버가 빈 요일을 받지 않는다.
    func toggling(_ day: Int) -> MorningCallSchedule {
        guard (0...6).contains(day) else { return self }
        var copy = self
        if weekdays.contains(day) {
            guard weekdays.count > 1 else { return self }
            copy.weekdays.removeAll { $0 == day }
        } else {
            copy.weekdays = (weekdays + [day]).sorted()
        }
        return copy
    }

    /// 시/분만 채운 `Date`. `DatePicker` 가 요구해서 만든다.
    var asDate: Date {
        var parts = DateComponents()
        parts.hour = hour
        parts.minute = minute
        return Calendar.current.date(from: parts) ?? Date()
    }

    init(hour: Int, minute: Int, weekdays: [Int] = MorningCallSchedule.everyDay) {
        self.hour = hour
        self.minute = minute
        let valid = Array(Set(weekdays.filter { (0...6).contains($0) })).sorted()
        self.weekdays = valid.isEmpty ? Self.everyDay : valid
    }

    /// 시각만 바꾸고 요일은 그대로 둔다.
    init(from date: Date, weekdays: [Int] = MorningCallSchedule.everyDay) {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        self.init(
            hour: parts.hour ?? MorningCall.defaultSchedule.hour,
            minute: parts.minute ?? MorningCall.defaultSchedule.minute,
            weekdays: weekdays
        )
    }

    private enum CodingKeys: String, CodingKey { case hour, minute, weekdays }

    /// 이전 버전이 기기에 남긴 값에는 요일이 없다. 그때는 매일로 읽는다.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            hour: try container.decode(Int.self, forKey: .hour),
            minute: try container.decode(Int.self, forKey: .minute),
            weekdays: try container.decodeIfPresent([Int].self, forKey: .weekdays) ?? Self.everyDay
        )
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
    /// 기기 알람(AlarmKit) 권한을 거부했다. 잠금 화면에서 계속 울리지 않고 푸시 한 번만 울린다.
    @Published private(set) var alarmsDenied = false
    /// 캐릭터별 서버 예약 시간대. 기기 시간대와 다르면 알람을 걸지 않는다.
    private var timezones: [String: String] = [:]
    /// 캐릭터별 서버 예약 버전. 기기 알람을 건 예약을 서버에 알릴 때 같이 보낸다.
    private var revisions: [String: Int] = [:]
    /// 서버가 이 기기에서는 받을 수 없다고 한 예약(`available_on_device == false`). 기기 알람을 걸지 않는다.
    private var unavailable: Set<String> = []
    private var names: [String: String] = [:]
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
        alarmsDenied = false
        timezones = [:]
        revisions = [:]
        unavailable = []
        names = [:]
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
                (String($0.character_id), MorningCallSchedule(hour: $0.hour, minute: $0.minute, weekdays: $0.weekdays))
            })
            timezones = Dictionary(uniqueKeysWithValues: rows.filter(\.enabled).map { (String($0.character_id), $0.timezone) })
            revisions = Dictionary(uniqueKeysWithValues: rows.filter(\.enabled).map { (String($0.character_id), $0.revision) })
            unavailable = Set(rows.filter { $0.enabled && $0.available_on_device == false }.map { String($0.character_id) })
            errorMessage = nil
            await syncAlarms()
            // 이전 버전의 기기 전용 예약은 계정 구분이 없었다. 서버 전환 후 중복 발송을 막는다.
            if let old = UserDefaults.standard.data(forKey: "morningCall.schedules"),
               let saved = try? JSONDecoder().decode([String: MorningCallSchedule].self, from: old),
               !saved.isEmpty {
                migrationNotice = LocaleStore.text("기기에만 저장된 이전 모닝콜은 종료했어요. 원하는 캐릭터의 모닝콜을 다시 신청해 주세요.")
            }
            await MorningCallNotifier.cancelLegacySchedules()
        } catch {
            guard generation == current else { return }
            errorMessage = error.localizedDescription
        }
    }

    /// 서버 예약을 기기 알람으로 맞춘다. 원본은 늘 서버 목록이다.
    ///
    /// 맞춘 뒤 "이 기기는 이 모닝콜을 기기 알람으로 울린다"를 서버에 알린다. 서버는 그 예약·버전의
    /// 회차 푸시를 이 기기에만 소리 없이 보낸다(알람과 푸시 소리가 겹치지 않게). 권한이 없으면
    /// null 을 알려 지금처럼 소리 푸시를 받는다.
    private func syncAlarms() async {
        alarmsDenied = MorningCallAlarms.isDenied && !schedules.isEmpty
        let mirrored = await MorningCallAlarms.sync(schedules.reduce(into: [:]) { result, item in
            // 이 기기로 울릴 수 없는 예약은 알람을 걸지 않는다. 서버도 이 기기에 회차 푸시를 보내지 않는다.
            guard !unavailable.contains(item.key) else { return }
            result[item.key] = MorningCallAlarms.Desired(
                schedule: item.value, timezone: timezones[item.key] ?? "", name: names[item.key],
                revision: revisions[item.key] ?? 0
            )
        })
        await PushTokenAPI.reportAlarms(mirrored)
    }

    func isOn(_ id: String) -> Bool { schedules[id] != nil }
    func schedule(for id: String) -> MorningCallSchedule { schedules[id] ?? MorningCall.defaultSchedule }

    @discardableResult
    func subscribe(_ id: String, name: String, at schedule: MorningCallSchedule) async -> Bool {
        names[id] = name
        return await mutate(id, schedule: schedule)
    }
    @discardableResult
    func unsubscribe(_ id: String) async -> Bool { await mutate(id, schedule: nil) }
    @discardableResult
    func setSchedule(_ schedule: MorningCallSchedule, name: String, for id: String) async -> Bool {
        guard isOn(id) else { return false }
        names[id] = name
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
                    ? LocaleStore.text("예약은 저장되지만 이 기기의 알림 등록이 아직 끝나지 않았어요. 잠시 후 앱을 다시 열어 주세요.")
                    : nil
                let saved = try await MorningCallAPI.save(id, schedule: schedule)
                guard generation == current, TokenStore.member?.id == member, !TokenStore.isGuest else { return false }
                schedules[id] = MorningCallSchedule(hour: saved.hour, minute: saved.minute, weekdays: saved.weekdays)
                timezones[id] = saved.timezone
                revisions[id] = saved.revision
                if saved.available_on_device == false { unavailable.insert(id) } else { unavailable.remove(id) }
                // 잠금 화면에서도 끌 때까지 울리게 기기 알람 권한을 신청 시점에 묻는다.
                await MorningCallAlarms.requestAuthorizationIfNeeded()
            } else {
                try await MorningCallAPI.remove(id)
                guard generation == current, TokenStore.member?.id == member, !TokenStore.isGuest else { return false }
                schedules.removeValue(forKey: id)
                timezones.removeValue(forKey: id)
                revisions.removeValue(forKey: id)
                unavailable.remove(id)
            }
            await syncAlarms()
            MorningCallNotifier.cancel(characterID: id)
            return true
        } catch {
            if generation == current { errorMessage = error.localizedDescription }
            return false
        }
    }
}

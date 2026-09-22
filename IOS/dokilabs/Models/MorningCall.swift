import Combine
import Foundation
import SwiftUI

/// 아침마다 여자친구가 거는 모닝콜. 캐릭터 한 명당 하나씩 붙는 월 정기 구독이다.
///
/// 통화 1회를 크레딧으로 사는 것(`ProfileView.callCreditCost`)과 성격이 다르다.
/// 이건 매달 결제되고 잔액과 무관하게 굴러가므로 크레딧 흐름에 섞지 않는다.
///
/// 서버에 구독 API가 아직 없어 기기에 저장한다.
/// `POST /api/v1/characters/{id}/morning-call` 이 생기면 `MorningCallStore` 의
/// 저장·삭제만 그 호출로 바꾸면 화면은 그대로 쓴다.
enum MorningCall {
    /// 캐릭터 한 명당 월 구독료(원). 서버 app_config(price.morning_call_monthly)가 원본이다.
    static var monthlyPrice: Int { PricingConfig.value("morning_call_monthly") }

    /// 결제가 붙기 전까지는 값을 매기지 않는다 — 결제되지 않는 가격표는 심사에서 걸린다.
    static var priceLabel: String {
        guard AppConfig.paymentsEnabled else {
            return LocaleStore.preferred.hasPrefix("ko") ? "무료" : "Free"
        }
        let amount = PricingConfig.currencyLabel(monthlyPrice)
        return LocaleStore.preferred.hasPrefix("ko") ? "월 \(amount)" : "\(amount)/month"
    }

    /// 기본 기상 시각. 처음 켜는 사람에게 시각부터 고르게 하면 그 자리에서 이탈한다.
    /// 흔한 값을 서버 설정(game.morning_call_default_hour)에서 받아 미리 넣어 둔다.
    static var defaultSchedule: MorningCallSchedule {
        MorningCallSchedule(hour: RemoteConfig.int("game.morning_call_default_hour", fallback: 7), minute: 0)
    }

    /// 여러 명을 구독했을 때 이번 달 청구액.
    static func monthlyTotalLabel(count: Int) -> String {
        guard AppConfig.paymentsEnabled else {
            return LocaleStore.preferred.hasPrefix("ko") ? "무료" : "Free"
        }
        let amount = PricingConfig.currencyLabel(monthlyPrice * count)
        return LocaleStore.preferred.hasPrefix("ko") ? "월 \(amount)" : "\(amount)/month"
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
    /// MY 탭 요약 줄과 모닝콜 화면이 같은 상태를 본다.
    /// 각자 인스턴스를 들면 한쪽에서 신청해도 다른 쪽은 예전 값을 그대로 들고 있는다.
    static let shared = MorningCallStore()

    @Published private(set) var schedules: [String: MorningCallSchedule] = [:]
    /// 알림 권한이 거부된 상태. 예약은 걸리지만 화면에 안 뜨므로 이 사실을 알려야 한다.
    @Published private(set) var notificationsDenied = false

    private let defaultsKey = "morningCall.schedules"

    init() {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey),
              let saved = try? JSONDecoder().decode([String: MorningCallSchedule].self, from: data)
        else { return }
        schedules = saved
    }

    func isOn(_ characterID: String) -> Bool {
        schedules[characterID] != nil
    }

    /// 구독 중이면 저장된 시각, 아니면 기본값. 시트가 항상 뭔가를 보여줄 수 있게 한다.
    func schedule(for characterID: String) -> MorningCallSchedule {
        schedules[characterID] ?? MorningCall.defaultSchedule
    }

    /// 신청. 저장과 동시에 기기에 알림을 예약한다.
    ///
    /// 저장만 하고 예약을 빼먹으면 화면에는 "매일 오전 7:00"이라고 떠 있는데 아침에는
    /// 아무 일도 안 일어난다. 그래서 이 둘은 언제나 같은 함수 안에서 함께 움직인다.
    func subscribe(_ characterID: String, name: String, at schedule: MorningCallSchedule) {
        schedules[characterID] = schedule
        persist()

        Task {
            let granted = await MorningCallNotifier.requestAuthorization()
            notificationsDenied = !granted
            guard granted else { return }
            MorningCallNotifier.schedule(characterID: characterID, name: name, at: schedule)
        }
    }

    func unsubscribe(_ characterID: String) {
        schedules.removeValue(forKey: characterID)
        persist()
        MorningCallNotifier.cancel(characterID: characterID)
    }

    /// 구독 중일 때만 시각을 옮긴다. 꺼 둔 캐릭터의 시각을 붙들고 있어 봐야 쓸 데가 없다.
    /// 같은 id 로 다시 예약하면 예전 것을 덮어쓰므로 따로 지울 필요가 없다.
    func setSchedule(_ schedule: MorningCallSchedule, name: String, for characterID: String) {
        guard isOn(characterID) else { return }
        schedules[characterID] = schedule
        persist()
        MorningCallNotifier.schedule(characterID: characterID, name: name, at: schedule)
    }

    /// 여자친구였다가 아닌 상태로 내려간 캐릭터의 구독은 남겨 두지 않는다.
    /// 그대로 두면 목록에 안 보이면서 청구액만 오르는, 설명할 수 없는 상태가 된다.
    func prune(keeping eligibleIDs: Set<String>) {
        let stale = schedules.keys.filter { !eligibleIDs.contains($0) }
        guard !stale.isEmpty else { return }
        stale.forEach { schedules.removeValue(forKey: $0) }
        persist()
        MorningCallNotifier.cancel(characterIDs: stale)
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(schedules) else { return }
        UserDefaults.standard.set(data, forKey: defaultsKey)
    }
}

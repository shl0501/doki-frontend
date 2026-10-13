import ActivityKit
import AlarmKit
import AppIntents
import Foundation
import SwiftUI
import UserNotifications

/// 서버 모닝콜 예약을 기기 알람(AlarmKit)으로 똑같이 걸어 둔다.
///
/// 일반 푸시는 잠금 화면에서 한 번만 울리고 끝난다. AlarmKit 알람은 시계 앱 알람처럼
/// 무음 모드에서도 끄거나 받을 때까지 소리·진동이 이어진다. 그래서 **울리는 것은 알람**,
/// **통화(회차·수락)는 지금처럼 서버 푸시**가 맡는다. 알람의 '받기'는 앱을 열고 같은 시각에
/// 도착한 모닝콜 푸시를 찾아 수신 화면을 띄운다.
///
/// 원본은 서버 예약이다. 앱을 켤 때·로그인할 때·신청/변경/해지할 때마다 서버 목록으로
/// 다시 맞추고(sync), 로그아웃하면 모두 지운다. 서버 예약의 시간대가 지금 기기 시간대와
/// 다르면 알람을 걸지 않는다 — 서버는 예약한 시간대로 보내므로 알람만 엉뚱한 시각에 울린다.
@MainActor
enum MorningCallAlarms {
    struct Desired: Equatable {
        var schedule: MorningCallSchedule
        var timezone: String
        var name: String?
        /// 서버 예약 버전. 알람을 건 예약을 서버에 알릴 때 쓴다.
        var revision: Int = 0
    }

    /// 서버에 알릴 "이 기기 알람으로 울리는 모닝콜" 하나.
    struct Mirrored: Equatable {
        var characterID: Int
        var revision: Int
    }

    /// 캐릭터별로 걸어 둔 알람. AlarmKit 은 메타데이터를 돌려주지 않아 직접 기억한다.
    struct Record: Codable, Equatable {
        var alarmID: UUID
        var hour: Int
        var minute: Int
        var weekdays: [Int]
        var name: String?

        func matches(_ desired: Desired) -> Bool {
            hour == desired.schedule.hour && minute == desired.schedule.minute
                && weekdays == desired.schedule.weekdays
                && (desired.name == nil || desired.name == name)
        }
    }

    private static let recordsKey = "morningCall.alarms.v1"

    static var isAuthorized: Bool { AlarmManager.shared.authorizationState == .authorized }
    static var isDenied: Bool { AlarmManager.shared.authorizationState == .denied }

    /// 신청할 때만 묻는다. 앱을 켜자마자 묻지 않는다(알림 권한과 같은 원칙).
    @discardableResult
    static func requestAuthorizationIfNeeded() async -> Bool {
        let manager = AlarmManager.shared
        if manager.authorizationState == .notDetermined {
            _ = try? await manager.requestAuthorization()
        }
        return manager.authorizationState == .authorized
    }

    /// 서버 예약 목록(enabled 만)에 맞춰 알람을 걸고 지운다. 권한이 없으면 아무것도 걸지 않는다.
    ///
    /// 실제로 알람이 걸린 예약을 돌려준다. 권한이 없으면 nil — 이 기기는 기기 알람을 쓰지 않으므로
    /// 서버가 지금처럼 소리 푸시를 보내야 한다. 시간대가 달라 건너뛴 예약·예약에 실패한 예약은 빠진다.
    @discardableResult
    static func sync(_ desired: [String: Desired], now timezone: String = TimeZone.current.identifier) async -> [Mirrored]? {
        let wanted = desired.filter { $0.value.timezone == timezone && Int($0.key) != nil }
        var records = loadRecords()
        let manager = AlarmManager.shared
        guard manager.authorizationState == .authorized else {
            // 권한을 뺐으면 걸어 둔 알람도 울리지 않는다. 기록만 비워 다음 허용 때 새로 건다.
            if !records.isEmpty { cancelAll() }
            return nil
        }
        let existing = Set(((try? manager.alarms) ?? []).map(\.id))
        // 서버 목록에는 이름이 없다. 시각만 바뀌어 다시 걸 때 이전 이름을 이어 쓴다.
        let previousNames = records.compactMapValues(\.name)
        for (characterID, record) in records {
            guard let target = wanted[characterID], record.matches(target), existing.contains(record.alarmID) else {
                try? manager.cancel(id: record.alarmID)
                records[characterID] = nil
                continue
            }
        }
        // 기록에 없는 이 앱의 알람(지난 설치·계정이 남긴 것)은 지운다.
        let kept = Set(records.values.map(\.alarmID))
        for id in existing where !kept.contains(id) { try? manager.cancel(id: id) }

        for (characterID, target) in wanted where records[characterID] == nil {
            let name = target.name ?? previousNames[characterID]
            let id = UUID()
            do {
                _ = try await manager.schedule(id: id, configuration: configuration(
                    characterID: Int(characterID) ?? 0, schedule: target.schedule, name: name
                ))
                records[characterID] = Record(
                    alarmID: id, hour: target.schedule.hour, minute: target.schedule.minute,
                    weekdays: target.schedule.weekdays, name: name
                )
            } catch {
                print("[morning-call] 알람 예약 실패 \(characterID): \(error)")
            }
        }
        saveRecords(records)
        return records.keys.compactMap { key -> Mirrored? in
            guard let characterID = Int(key), let revision = wanted[key]?.revision, revision > 0 else { return nil }
            return Mirrored(characterID: characterID, revision: revision)
        }.sorted { $0.characterID < $1.characterID }
    }

    /// 로그아웃·계정 전환 때. 이 앱이 건 알람을 모두 지운다.
    static func cancelAll() {
        let manager = AlarmManager.shared
        for alarm in (try? manager.alarms) ?? [] { try? manager.cancel(id: alarm.id) }
        saveRecords([:])
    }

    static func hasAlarm(characterID: Int) -> Bool {
        loadRecords()[String(characterID)] != nil
    }

    /// 수신 화면이 떴거나 통화가 끝났으면 울리고 있는 알람을 멈춘다. 반복 예약은 그대로 남는다.
    static func stopAlerting(characterID: Int) {
        guard let id = loadRecords()[String(characterID)]?.alarmID else { return }
        let alerting = ((try? AlarmManager.shared.alarms) ?? []).contains { $0.id == id && $0.state == .alerting }
        if alerting { try? AlarmManager.shared.stop(id: id) }
    }

    /// 받을 수 있는 시간이 지났는데 아직 울리는 알람을 멈춘다. 앱으로 돌아올 때의 안전망이다 —
    /// 부재중 푸시(`morning_call_missed`)로 앱이 깨어나지 못했을 수 있다.
    ///
    /// 회차 만료 시각은 기기에 없으므로 알람 시각에 서버의 받을 수 있는 시간(30초)을 더해 본다.
    static func stopStale(now: Date = Date(), ringWindow: TimeInterval = 30) {
        let alerting = Set(((try? AlarmManager.shared.alarms) ?? []).filter { $0.state == .alerting }.map(\.id))
        guard !alerting.isEmpty else { return }
        let calendar = Calendar.current
        for record in loadRecords().values where alerting.contains(record.alarmID) {
            guard let fired = calendar.date(bySettingHour: record.hour, minute: record.minute, second: 0, of: now),
                  now.timeIntervalSince(fired) > ringWindow else { continue }
            try? AlarmManager.shared.stop(id: record.alarmID)
        }
    }

    /// 알람의 '받기'. 같은 시각에 온 모닝콜 푸시를 찾아 수신 화면을 띄운다.
    static func answer(characterID: Int) {
        stopAlerting(characterID: characterID)
        MorningCallInbox.shared.awaitAlarmAnswer(characterID: characterID)
    }

    // MARK: - 구성

    nonisolated static func localeWeekday(_ day: Int) -> Locale.Weekday? {
        switch day {
        case 0: .monday
        case 1: .tuesday
        case 2: .wednesday
        case 3: .thursday
        case 4: .friday
        case 5: .saturday
        case 6: .sunday
        default: nil
        }
    }

    nonisolated static func alarmSchedule(_ schedule: MorningCallSchedule) -> Alarm.Schedule {
        .relative(.init(
            time: .init(hour: schedule.hour, minute: schedule.minute),
            repeats: .weekly(schedule.weekdays.compactMap(localeWeekday))
        ))
    }

    nonisolated static func title(name: String?) -> String {
        guard let name, !name.isEmpty else { return "모닝콜이 왔어요" }
        return "\(name)의 모닝콜"
    }

    private static func configuration(
        characterID: Int, schedule: MorningCallSchedule, name: String?
    ) -> AlarmManager.AlarmConfiguration<MorningCallAlarmMetadata> {
        let answer = AlarmButton(text: "받기", textColor: .white, systemImageName: "phone.fill")
        let alert = AlarmPresentation.Alert(
            title: LocalizedStringResource(String.LocalizationValue(title(name: name))),
            secondaryButton: answer,
            secondaryButtonBehavior: .custom
        )
        let attributes = AlarmAttributes(
            presentation: AlarmPresentation(alert: alert),
            metadata: MorningCallAlarmMetadata(characterID: characterID),
            tintColor: MorningCall.tint
        )
        return .alarm(
            schedule: alarmSchedule(schedule),
            attributes: attributes,
            secondaryIntent: AnswerMorningCallIntent(characterID: characterID)
        )
    }

    private static func loadRecords() -> [String: Record] {
        guard let data = UserDefaults.standard.data(forKey: recordsKey),
              let records = try? JSONDecoder().decode([String: Record].self, from: data) else { return [:] }
        return records
    }

    private static func saveRecords(_ records: [String: Record]) {
        if records.isEmpty {
            UserDefaults.standard.removeObject(forKey: recordsKey)
        } else if let data = try? JSONEncoder().encode(records) {
            UserDefaults.standard.set(data, forKey: recordsKey)
        }
    }
}

struct MorningCallAlarmMetadata: AlarmMetadata {
    var characterID: Int
}

/// 알람 화면의 '받기'. 앱을 열고 수신 화면을 띄운다.
struct AnswerMorningCallIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "모닝콜 받기"
    static let openAppWhenRun = true
    static let isDiscoverable = false

    @Parameter(title: "캐릭터")
    var characterID: Int

    init() {}
    init(characterID: Int) { self.characterID = characterID }

    @MainActor
    func perform() async throws -> some IntentResult {
        MorningCallAlarms.answer(characterID: characterID)
        return .result()
    }
}

import XCTest
@testable import dokilabs

final class MorningCallScheduleTests: XCTestCase {
    func testWeekdayLabels() {
        XCTAssertEqual(MorningCallSchedule.weekdaysLabel(Array(0...6)), "매일")
        XCTAssertEqual(MorningCallSchedule.weekdaysLabel([0, 1, 2, 3, 4]), "평일")
        XCTAssertEqual(MorningCallSchedule.weekdaysLabel([6, 5]), "주말")
        XCTAssertEqual(MorningCallSchedule.weekdaysLabel([4, 0, 2]), "월·수·금")
        XCTAssertEqual(MorningCallSchedule(hour: 7, minute: 5, weekdays: [0, 1, 2, 3, 4]).summary, "평일 오전 7:05")
    }

    func testInitNormalizesWeekdaysAndNeverLeavesThemEmpty() {
        XCTAssertEqual(MorningCallSchedule(hour: 7, minute: 0, weekdays: [3, 3, 1, 9, -1]).weekdays, [1, 3])
        XCTAssertEqual(MorningCallSchedule(hour: 7, minute: 0, weekdays: []).weekdays, Array(0...6))
    }

    func testToggleKeepsAtLeastOneDay() {
        let only = MorningCallSchedule(hour: 7, minute: 0, weekdays: [2])
        XCTAssertEqual(only.toggling(2), only)
        XCTAssertEqual(only.toggling(0).weekdays, [0, 2])
        XCTAssertEqual(only.toggling(0).toggling(2).weekdays, [0])
        XCTAssertEqual(only.toggling(7), only)
    }

    func testLegacyStoredValueWithoutWeekdaysDecodesAsEveryDay() throws {
        let data = Data(#"{"hour":6,"minute":30}"#.utf8)
        let decoded = try JSONDecoder().decode(MorningCallSchedule.self, from: data)
        XCTAssertEqual(decoded, MorningCallSchedule(hour: 6, minute: 30))
        XCTAssertEqual(decoded.weekdays, Array(0...6))
    }

    func testBackgroundDownscaleKeepsAspectRatio() {
        XCTAssertEqual(MorningCallBackground.targetSize(for: CGSize(width: 3000, height: 4000)), CGSize(width: 1200, height: 1600))
        XCTAssertEqual(MorningCallBackground.targetSize(for: CGSize(width: 800, height: 600)), CGSize(width: 800, height: 600))
    }

    func testBackgroundPathIsPerMemberAndRejectsBadIDs() {
        let a = MorningCallBackground.fileURL(characterID: "7", member: 1)
        let b = MorningCallBackground.fileURL(characterID: "7", member: 2)
        XCTAssertNotNil(a)
        XCTAssertNotEqual(a, b)
        XCTAssertNil(MorningCallBackground.fileURL(characterID: "../x", member: 1))
        XCTAssertNil(MorningCallBackground.fileURL(characterID: "7", member: nil))
    }

    func testRingVibratesContinuously() {
        XCTAssertLessThanOrEqual(MorningCallIncomingView.vibrationInterval, .seconds(1.5))
    }
}

import AlarmKit

@MainActor
final class MorningCallAlarmTests: XCTestCase {
    func testServerWeekdaysMapToLocaleWeekdays() {
        XCTAssertEqual((0...6).compactMap(MorningCallAlarms.localeWeekday),
                       [.monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday])
        XCTAssertNil(MorningCallAlarms.localeWeekday(7))
    }

    func testAlarmScheduleRepeatsOnChosenDaysAtLocalTime() {
        let schedule = MorningCallSchedule(hour: 6, minute: 45, weekdays: [0, 2, 4])
        XCTAssertEqual(MorningCallAlarms.alarmSchedule(schedule), .relative(.init(
            time: .init(hour: 6, minute: 45), repeats: .weekly([.monday, .wednesday, .friday])
        )))
    }

    func testAlarmTitleFallsBackWithoutName() {
        XCTAssertEqual(MorningCallAlarms.title(name: "유나"), "유나의 모닝콜")
        XCTAssertEqual(MorningCallAlarms.title(name: nil), "모닝콜이 왔어요")
    }

    func testRecordMatchIgnoresMissingNameButNotTimeOrDays() {
        let record = MorningCallAlarms.Record(alarmID: UUID(), hour: 7, minute: 0, weekdays: [0, 1], name: "유나")
        func desired(_ s: MorningCallSchedule, _ name: String?) -> MorningCallAlarms.Desired {
            .init(schedule: s, timezone: "Asia/Seoul", name: name)
        }
        XCTAssertTrue(record.matches(desired(MorningCallSchedule(hour: 7, minute: 0, weekdays: [0, 1]), nil)))
        XCTAssertFalse(record.matches(desired(MorningCallSchedule(hour: 7, minute: 0, weekdays: [0, 1]), "서린")))
        XCTAssertFalse(record.matches(desired(MorningCallSchedule(hour: 7, minute: 5, weekdays: [0, 1]), nil)))
        XCTAssertFalse(record.matches(desired(MorningCallSchedule(hour: 7, minute: 0, weekdays: [0]), nil)))
    }
}

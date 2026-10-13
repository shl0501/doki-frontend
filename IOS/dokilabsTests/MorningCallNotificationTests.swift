import XCTest
@testable import dokilabs

final class MorningCallNotificationTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    func payload(expiry: Date) -> [AnyHashable: Any] {
        ["type": "morning_call", "occurrence_id": "42", "character_id": "7",
         "expires_at": ISO8601DateFormatter().string(from: expiry)]
    }
    func testValidNotificationAndExpiryBoundary() {
        let value = MorningCallNotification(userInfo: payload(expiry: now.addingTimeInterval(120)), now: now)
        XCTAssertEqual(value?.id, 42)
        XCTAssertEqual(value?.characterID, 7)
        XCTAssertNil(MorningCallNotification(userInfo: payload(expiry: now), now: now))
        XCTAssertNil(MorningCallNotification(userInfo: payload(expiry: now.addingTimeInterval(-1)), now: now))
    }
    func testRejectsMalformedAndUnrelatedNotifications() {
        for field in ["type", "occurrence_id", "character_id", "expires_at"] {
            var body = payload(expiry: now.addingTimeInterval(60))
            body[field] = "invalid"
            XCTAssertNil(MorningCallNotification(userInfo: body, now: now))
        }
        var body = payload(expiry: now.addingTimeInterval(60))
        body["occurrence_id"] = "-1"
        XCTAssertNil(MorningCallNotification(userInfo: body, now: now))
    }
    @MainActor
    func testDismissedOccurrenceCannotReopenAndAccountResetClearsIt() {
        let inbox = MorningCallInbox()
        let body: [AnyHashable: Any] = ["type": "morning_call", "occurrence_id": "42", "character_id": "7",
            "expires_at": ISO8601DateFormatter().string(from: Date().addingTimeInterval(120))]
        let value = MorningCallNotification(userInfo: body)!
        inbox.open(value)
        XCTAssertEqual(inbox.pending?.id, 42)
        inbox.dismiss(completed: true)
        inbox.open(value)
        XCTAssertNil(inbox.pending)
        inbox.reset()
        inbox.open(value)
        XCTAssertEqual(inbox.pending?.id, 42)
    }

    func testMissedPushIsNotACallAndClosesTheIncomingScreen() {
        let missedBody: [AnyHashable: Any] = ["type": "morning_call_missed", "occurrence_id": "42", "character_id": "7",
            "scheduled_at": "2026-10-12T22:30:00+00:00", "title": "부재중 모닝콜 · 유나", "body": "모닝콜을 놓쳤어요."]
        XCTAssertNil(MorningCallNotification(userInfo: missedBody))
        let missed = MorningCallMissed(userInfo: missedBody)!
        XCTAssertEqual(missed.id, 42)
        XCTAssertEqual(missed.characterID, 7)
        XCTAssertNil(MorningCallMissed(userInfo: missedBody.merging(["occurrence_id": "0"]) { $1 }))

        let inbox = MorningCallInbox()
        let call = MorningCallNotification(userInfo: ["type": "morning_call", "occurrence_id": "42", "character_id": "7",
            "expires_at": ISO8601DateFormatter().string(from: Date().addingTimeInterval(20))])!
        inbox.open(call)
        XCTAssertEqual(inbox.pending?.id, 42)
        inbox.missed(missed)
        XCTAssertNil(inbox.pending)
        // 늦게 도착한 같은 회차 푸시로 다시 열리지 않는다.
        inbox.open(call)
        XCTAssertNil(inbox.pending)
    }
}

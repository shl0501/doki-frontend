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
}

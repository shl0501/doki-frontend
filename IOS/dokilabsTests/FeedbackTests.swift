import XCTest
@testable import dokilabs

final class FeedbackTests: XCTestCase {
    func testAsksOnlyWhenEnabledAndNotSubmitted() throws {
        func status(_ json: String) throws -> FeedbackStatus {
            try JSONDecoder().decode(FeedbackStatus.self, from: Data(json.utf8))
        }
        XCTAssertTrue(try status(#"{"enabled":true,"reward":30,"submitted":false}"#).shouldAsk)
        XCTAssertFalse(try status(#"{"enabled":true,"reward":30,"submitted":true}"#).shouldAsk)
        XCTAssertFalse(try status(#"{"enabled":false,"reward":30,"submitted":false}"#).shouldAsk)
        // 서버가 ask 를 주면 그것만 따른다(닫은 지 며칠 안 됐거나 세 번 닫았으면 false).
        XCTAssertFalse(try status(#"{"enabled":true,"reward":30,"submitted":false,"ask":false}"#).shouldAsk)
        XCTAssertTrue(try status(#"{"enabled":true,"reward":30,"submitted":false,"ask":true}"#).shouldAsk)
    }

    func testBodyClampsRatingAndDropsBlankComment() throws {
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: FeedbackAPI.body(rating: 9, comment: "  ", locale: "es-ES")) as? [String: Any])
        XCTAssertEqual(body["rating"] as? Int, 5)
        XCTAssertTrue(body["comment"] is NSNull)
        XCTAssertEqual(body["platform"] as? String, "ios")
    }

    func testStoreReviewOnlyForHighRatings() {
        XCTAssertFalse(FeedbackClaim.asksStoreReview(rating: 3))
        XCTAssertTrue(FeedbackClaim.asksStoreReview(rating: 4))
    }
}

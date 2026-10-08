import XCTest
@testable import dokilabs

final class AffinityVisibilityTests: XCTestCase {
    func testSeventhReplyHidesScoreBeforeAssessmentArrives() {
        XCTAssertFalse(AffinityLabels.isHidden(usedTurns: 6, assessedTurn: 6))
        XCTAssertTrue(AffinityLabels.isHidden(usedTurns: 7, assessedTurn: 6))
        XCTAssertTrue(AffinityLabels.isHidden(usedTurns: 7, assessedTurn: 7))
        XCTAssertTrue(AffinityLabels.isHidden(usedTurns: 10, assessedTurn: 10))
    }

    func testRestoredCallStaysHiddenAndNewStageResets() {
        XCTAssertTrue(AffinityLabels.isHidden(usedTurns: 0, assessedTurn: 8))
        XCTAssertFalse(AffinityLabels.isHidden(usedTurns: 0))
        XCTAssertFalse(AffinityLabels.isHidden(usedTurns: 6, assessedTurn: 6))
    }
}

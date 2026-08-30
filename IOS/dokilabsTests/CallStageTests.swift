import XCTest
@testable import dokilabs

final class CallStageTests: XCTestCase {
    override func setUp() {
        super.setUp()
        RelationshipStage.clear()
    }

    override func tearDown() {
        RelationshipStage.clear()
        super.tearDown()
    }

    func testFirstCallOnlyUnlocksStageOne() {
        assertStages(
            reachedStage: nil,
            expected: [(true, false, true), (false, false, false), (false, false, false)]
        )
    }

    func testClearedStageUnlocksExactlyTheNextStage() {
        assertStages(
            reachedStage: 1,
            expected: [(true, true, false), (true, false, true), (false, false, false)]
        )
        assertStages(
            reachedStage: 2,
            expected: [(true, true, false), (true, true, false), (true, false, true)]
        )
    }

    func testGirlfriendStageLeavesEveryStageCleared() {
        assertStages(
            reachedStage: 3,
            expected: [(true, true, false), (true, true, false), (true, true, false)]
        )
    }

    private func assertStages(
        reachedStage: Int?,
        expected: [(unlocked: Bool, cleared: Bool, playable: Bool)],
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let characterID = "call-stage-test"
        RelationshipStage.clear()
        if let reachedStage {
            RelationshipStage.apply(characterID: characterID, stage: reachedStage)
        }

        let actual = CallStage.all(for: characterID)
        XCTAssertEqual(actual.count, expected.count, file: file, line: line)
        for (stage, state) in zip(actual, expected) {
            XCTAssertEqual(stage.isUnlocked, state.unlocked, file: file, line: line)
            XCTAssertEqual(stage.isCleared, state.cleared, file: file, line: line)
            XCTAssertEqual(stage.isPlayable, state.playable, file: file, line: line)
        }
    }
}
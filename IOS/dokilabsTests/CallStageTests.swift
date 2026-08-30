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

    func testMissionBadgePrefersActiveCallStageOverCompletedRelationshipStage() {
        let activeStage = CallStage(
            index: 2,
            name: "썸타는 중",
            isUnlocked: true,
            isCleared: false,
            previousName: "알아가는 중"
        )

        let stage = CallMission.stageIndex(
            activeStage: activeStage,
            completedRelationshipStage: 1
        )

        XCTAssertEqual(stage, 2)
    }

    func testMissionBadgeUsesCompletedRelationshipStageWithoutActiveCallStage() {
        let stage = CallMission.stageIndex(
            activeStage: nil,
            completedRelationshipStage: 2
        )

        XCTAssertEqual(stage, 2)
    }

    func testMissionBadgeDefaultsToFirstStageWithoutActiveOrCompletedStage() {
        let stage = CallMission.stageIndex(
            activeStage: nil,
            completedRelationshipStage: nil
        )

        XCTAssertEqual(stage, 1)
    }

    func testCatalogCopiesServerUnlockFlagsInsteadOfRelationshipCache() throws {
        RelationshipStage.apply(characterID: "1", stage: 3)
        let detail = try makeDetail(stage: 0, options: [
            option(1, "알아가는 중", "relationship", true),
            option(2, "썸타는 중", "relationship", false),
        ])

        let catalog = try CallStageCatalog(validating: detail)

        XCTAssertEqual(catalog.stages.map(\.isUnlocked), [true, false])
        XCTAssertEqual(catalog.stages.map(\.isCleared), [false, false])
    }

    func testClearedStageMakesServerUnlockedNextStageFirstPlayable() throws {
        let detail = try makeDetail(stage: 1, options: [
            option(1, "알아가는 중", "relationship", true),
            option(2, "썸타는 중", "relationship", true),
            option(3, "여자친구", "relationship", false),
        ])

        let catalog = try CallStageCatalog(validating: detail)

        XCTAssertTrue(catalog.stage(index: 1)!.isCleared)
        XCTAssertEqual(catalog.firstPlayable?.index, 2)
        XCTAssertEqual(catalog.stage(index: 2)?.previousName, "알아가는 중")
    }

    func testUnlockedBonusIsPlayableButNeverMarkedCleared() throws {
        let detail = try makeDetail(stage: 3, options: [
            option(1, "알아가는 중", "relationship", true),
            option(2, "썸타는 중", "relationship", true),
            option(3, "여자친구", "relationship", true),
            option(4, "특전", "bonus", true),
        ])

        let bonus = try CallStageCatalog(validating: detail).stage(index: 4)

        XCTAssertEqual(bonus?.previousName, "여자친구")
        XCTAssertEqual(bonus?.isCleared, false)
        XCTAssertEqual(bonus?.isPlayable, true)
    }

    func testCatalogRejectsEmptyAndDuplicateStages() throws {
        let empty = try makeDetail(stage: 0, options: [])
        XCTAssertThrowsError(try CallStageCatalog(validating: empty)) {
            XCTAssertEqual($0 as? CallStageCatalogError, .emptyStages)
        }

        let duplicate = try makeDetail(stage: 0, options: [
            option(1, "첫 번째", "relationship", true),
            option(1, "중복", "relationship", true),
        ])
        XCTAssertThrowsError(try CallStageCatalog(validating: duplicate)) {
            XCTAssertEqual($0 as? CallStageCatalogError, .duplicateIndex(1))
        }
    }

    func testNextPlayableNeverReturnsServerLockedStage() throws {
        let detail = try makeDetail(stage: 1, options: [
            option(1, "알아가는 중", "relationship", true),
            option(2, "썸타는 중", "relationship", false),
            option(3, "여자친구", "relationship", true),
        ])

        let catalog = try CallStageCatalog(validating: detail)

        XCTAssertEqual(catalog.nextPlayable(after: 1)?.index, 3)
        XCTAssertFalse(catalog.stage(index: 2)!.isPlayable)
    }

    private func option(
        _ index: Int,
        _ label: String,
        _ kind: String,
        _ unlocked: Bool
    ) -> [String: Any] {
        [
            "index": index,
            "label": label,
            "kind": kind,
            "unlocked": unlocked,
        ]
    }

    private func makeDetail(
        stage: Int,
        options: [[String: Any]],
        availableStages: [Int] = []
    ) throws -> CharacterProfileDetail {
        let data = try JSONSerialization.data(withJSONObject: [
            "id": 1,
            "stage": stage,
            "available_stages": availableStages,
            "stages": options,
        ])
        return try JSONDecoder().decode(CharacterProfileDetail.self, from: data)
    }
}

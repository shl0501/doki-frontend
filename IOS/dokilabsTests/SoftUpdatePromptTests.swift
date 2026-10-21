import XCTest
@testable import dokilabs

/// "새 버전이 있어요" 안내: 버전 비교와 [나중에] 뒤 다시 묻지 않기.
@MainActor
final class SoftUpdatePromptTests: XCTestCase {

    private var defaults: UserDefaults!
    private let suite = "SoftUpdatePromptTests"

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    // MARK: - AppVersion

    func testCompareTreatsMissingPartsAsZero() {
        XCTAssertTrue(AppVersion.compare("1.1", isOlderThan: "1.2"))
        XCTAssertTrue(AppVersion.compare("1.9", isOlderThan: "1.10"))
        XCTAssertFalse(AppVersion.compare("1.1", isOlderThan: "1.1.0"))
        XCTAssertFalse(AppVersion.compare("1.1.0", isOlderThan: "1.1"))
        XCTAssertFalse(AppVersion.compare("2.0", isOlderThan: "1.9.9"))
        XCTAssertTrue(AppVersion.compare("1.1.36", isOlderThan: "1.1.41"))
    }

    func testInstalledAppendsBuildOnlyWhenLatestHasOneMorePart() {
        XCTAssertEqual(AppVersion.installed(marketing: "1.1", build: "36", comparedWith: "1.2"), "1.1")
        XCTAssertEqual(AppVersion.installed(marketing: "1.1", build: "36", comparedWith: "1.1.41"), "1.1.36")
        XCTAssertEqual(AppVersion.installed(marketing: "1.1.0", build: "36", comparedWith: "1.1.1"), "1.1.0")
        XCTAssertEqual(AppVersion.installed(marketing: "1.1", build: "", comparedWith: "1.1.41"), "1.1")
    }

    // MARK: - SoftUpdatePolicy

    private func prompt(latest: String, minimum: String = "", dismissed: String? = nil,
                        marketing: String = "1.1", build: String = "36") -> String? {
        SoftUpdatePolicy.versionToPrompt(marketing: marketing, build: build, latest: latest,
                                         minimum: minimum, dismissed: dismissed)
    }

    func testPromptsWhenInstalledIsOlderThanLatest() {
        XCTAssertEqual(prompt(latest: "1.2"), "1.2")
        XCTAssertEqual(prompt(latest: "1.1.41"), "1.1.41")   // 같은 1.1 의 새 빌드
    }

    func testNoPromptWhenUpToDateOrUnset() {
        XCTAssertNil(prompt(latest: "1.1"))
        XCTAssertNil(prompt(latest: "1.1.36"))
        XCTAssertNil(prompt(latest: "1.0"))
        XCTAssertNil(prompt(latest: ""))
        XCTAssertNil(prompt(latest: "0"))
    }

    func testForceGateCaseIsLeftToForceUpdateView() {
        XCTAssertNil(prompt(latest: "1.3", minimum: "1.2"))     // 1.1 < 1.2 → 강제 화면 몫
        XCTAssertEqual(prompt(latest: "1.3", minimum: "1.1"), "1.3")
        XCTAssertEqual(prompt(latest: "1.3", minimum: "0"), "1.3")
    }

    func testDismissedVersionIsNotAskedAgainButNewerIs() {
        XCTAssertNil(prompt(latest: "1.2", dismissed: "1.2"))
        XCTAssertEqual(prompt(latest: "1.3", dismissed: "1.2"), "1.3")
    }

    // MARK: - SoftUpdatePrompt (UserDefaults)

    func testLaterRemembersVersionAcrossInstances() {
        let first = SoftUpdatePrompt(defaults: defaults)
        first.evaluate(latest: "1.2", minimum: "", marketing: "1.1", build: "36")
        XCTAssertEqual(first.pendingVersion, "1.2")
        first.dismiss()
        XCTAssertNil(first.pendingVersion)
        XCTAssertEqual(defaults.string(forKey: SoftUpdatePolicy.dismissedKey), "1.2")

        let next = SoftUpdatePrompt(defaults: defaults)
        next.evaluate(latest: "1.2", minimum: "", marketing: "1.1", build: "36")
        XCTAssertNil(next.pendingVersion)
        next.evaluate(latest: "1.2.1", minimum: "", marketing: "1.1", build: "36")
        XCTAssertEqual(next.pendingVersion, "1.2.1")
    }
}

import XCTest
@testable import dokilabs

final class MobileQAImprovementsTests: XCTestCase {
    func testHistoryFailureAndLoadingNeverTriggerOpeningOrSend() {
        for state in [ConversationHistoryState.loading, .failed] {
            XCTAssertFalse(state.allowsOpening)
            XCTAssertFalse(state.allowsSending)
        }
        XCTAssertFalse(ConversationHistoryState.loaded.allowsOpening)
        XCTAssertTrue(ConversationHistoryState.loaded.allowsSending)
        XCTAssertTrue(ConversationHistoryState.empty.allowsOpening)
    }

    func testAffinityLabelsForEveryLanguageCategoryAndSign() {
        for locale in LocaleStore.supported {
            for category in ["INTEREST", "CARE", "CHARM", "SINCERITY", "CERTAINTY"] {
                let positive = AffinityLabels.delta(3, category: category, locale: locale)
                let negative = AffinityLabels.delta(-2, category: category, locale: locale)
                XCTAssertTrue(positive.hasSuffix(" +3"))
                XCTAssertTrue(negative.hasSuffix(" -2"))
                XCTAssertEqual(positive.dropLast(3), negative.dropLast(3))
                if locale != "ko-KR" { XCTAssertNil(positive.range(of: "[가-힣]", options: .regularExpression)) }
            }
            XCTAssertFalse(AffinityLabels.delta(0, category: "CARE", locale: locale).contains("0"))
        }
        XCTAssertEqual(AffinityLabels.delta(2, category: nil, locale: "en-US"), "+2")
        XCTAssertEqual(AffinityLabels.delta(-2, category: "NEW", locale: "hi-IN"), "-2")
    }

    func testSuccessBenefitsAndActionAreTranslatedForAllSupportedLanguages() {
        let keys = ["언제든 통화", "더 편하게, 더 가까이", "특별한 순간", "통화 속 새로운 모습", "아침 인사", "모닝콜로 시작하는 하루", "새로운 장면", "대화 단계에 따라 달라지는 모습", "우리 이야기 시작하기"]
        for locale in LocaleStore.supported.filter({ $0 != "ko-KR" }) {
            for key in keys {
                let text = LocaleStore.text(key, locale: locale)
                XCTAssertNotEqual(text, key, "Missing translation: \(locale) \(key)")
                XCTAssertNil(text.range(of: "[가-힣]", options: .regularExpression))
            }
        }
    }
}

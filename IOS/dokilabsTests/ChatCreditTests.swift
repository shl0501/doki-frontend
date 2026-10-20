import XCTest
@testable import dokilabs

/// 채팅 메시지 과금(api-svc #185): 402 → 크레딧 부족 상태, 입력창 위 안내 노출 기준.
final class ChatCreditTests: XCTestCase {
    func testCreditShortageIsRecognizedFromEverySendPath() {
        // 예전 전송(ConversationAPI.send)은 금액을 싣는다.
        let legacy = InsufficientCreditError.parse(
            status: 402,
            data: Data(#"{"detail":{"code":"INSUFFICIENT_CREDIT","message":"m","required":10,"available":3}}"#.utf8)
        )
        XCTAssertNotNil(legacy)
        XCTAssertEqual(ChatMessageCredit.shortage(from: legacy!), InsufficientCreditError(required: 10, available: 3))

        // 스트림 402 는 코드만 남는다.
        let stream = ConversationStreamAPI.StreamError.server(status: 402, code: "INSUFFICIENT_CREDIT")
        XCTAssertEqual(ChatMessageCredit.shortage(from: stream), InsufficientCreditError(required: nil, available: nil))
        XCTAssertEqual(
            ChatMessageCredit.shortage(from: CallSessionError.insufficientCredit(.init(required: 10, available: 0))),
            InsufficientCreditError(required: 10, available: 0)
        )
    }

    func testOtherFailuresStayGenericErrors() {
        XCTAssertNil(ChatMessageCredit.shortage(from: ConversationStreamAPI.StreamError.server(status: 402, code: "SUBSCRIPTION_REQUIRED")))
        XCTAssertNil(ChatMessageCredit.shortage(from: ConversationStreamAPI.StreamError.server(status: 429, code: "INSUFFICIENT_CREDIT")))
        XCTAssertNil(ChatMessageCredit.shortage(from: ConversationAPIError.server(message: "x")))
        XCTAssertNil(ChatMessageCredit.shortage(from: URLError(.timedOut)))
    }

    func testShortageDetailPrefersServerAmountThenRemoteConfig() {
        let en = "en-US"
        let original = LocaleStore.preferred
        LocaleStore.preferred = en
        defer { LocaleStore.preferred = original }
        XCTAssertEqual(ChatMessageCredit.shortageDetail(.init(required: 10, available: 2), fallbackCost: 7), "Each message costs 10 credits")
        XCTAssertEqual(ChatMessageCredit.shortageDetail(.init(required: nil, available: nil), fallbackCost: 7), "Each message costs 7 credits")
        XCTAssertNil(ChatMessageCredit.shortageDetail(.init(required: nil, available: nil), fallbackCost: 0))
    }

    func testHintShowsOnlyWhenMessagesCostCredits() {
        XCTAssertNil(ChatMessageCredit.hint(cost: 0))
        XCTAssertNil(ChatMessageCredit.hint(cost: -1))
        XCTAssertNotNil(ChatMessageCredit.hint(cost: 10))
        XCTAssertTrue(ChatMessageCredit.hint(cost: 10)?.contains("10") == true)
    }

    func testChatCreditStringsAreTranslated() {
        for locale in LocaleStore.supported where locale != "ko-KR" {
            for key in ["메시지 1개 {n}크레딧", "메시지 1개에 {n}크레딧", "크레딧이 부족해요", "충전하기"] {
                XCTAssertNotEqual(LocaleStore.text(key, locale: locale), key, "\(locale): \(key)")
            }
        }
    }
}

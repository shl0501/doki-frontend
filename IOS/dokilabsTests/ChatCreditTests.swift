import XCTest
@testable import dokilabs

/// 채팅 메시지 과금(api-svc #185): 402 → 크레딧 부족 상태.
final class ChatCreditTests: XCTestCase {
    func testCreditShortageIsRecognizedFromEverySendPath() {
        // 몸통을 읽는 경로(통화 API)는 금액을 싣는다.
        let parsed = InsufficientCreditError.parse(
            status: 402,
            data: Data(#"{"detail":{"code":"INSUFFICIENT_CREDIT","message":"m","required":10,"available":3}}"#.utf8)
        )
        XCTAssertNotNil(parsed)
        XCTAssertEqual(ChatMessageCredit.shortage(from: parsed!), InsufficientCreditError(required: 10, available: 3))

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

    func testChatCreditStringsAreTranslated() {
        for locale in LocaleStore.supported where locale != "ko-KR" {
            for key in ["크레딧이 부족해요", "충전하기"] {
                XCTAssertNotEqual(LocaleStore.text(key, locale: locale), key, "\(locale): \(key)")
            }
        }
    }
}

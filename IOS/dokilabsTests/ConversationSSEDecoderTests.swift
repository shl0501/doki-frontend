import XCTest
@testable import dokilabs

final class ConversationSSEDecoderTests: XCTestCase {
    func testTestTargetLoadsApplicationModule() {
        XCTAssertFalse(String(describing: ConversationStreamAPI.self).isEmpty)
    }
}

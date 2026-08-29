import XCTest
@testable import dokilabs

final class ConversationSSEDecoderTests: XCTestCase {
    func testTestTargetLoadsApplicationModule() {
        XCTAssertFalse(String(describing: ConversationStreamAPI.self).isEmpty)
    }

    func testLFAndCRLFDelimiters() throws {
        var decoder = ConversationSSEDecoder()
        let lf = try decoder.feed(Data("event: a\ndata: one\n\n".utf8))
        XCTAssertEqual(lf.map(\.event), ["a"])
        XCTAssertEqual(lf.map { String(data: $0.data ?? Data(), encoding: .utf8) }, ["one"])
        let crlf = try decoder.feed(Data("event: b\r\ndata: two\r\n\r\n".utf8))
        XCTAssertEqual(crlf.map(\.event), ["b"])
        XCTAssertEqual(crlf.map { String(data: $0.data ?? Data(), encoding: .utf8) }, ["two"])
    }

    func testKoreanUTF8SplitAcrossEveryByte() throws {
        let frame = Data("event: draft_delta\ndata: \u{D55C}\u{AE00}\n\n".utf8)
        var decoder = ConversationSSEDecoder()
        var events: [SSEFrame] = []
        for byte in frame {
            events += try decoder.feed(Data([byte]))
        }
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(String(data: events[0].data ?? Data(), encoding: .utf8), "\u{D55C}\u{AE00}")
    }

    func testMultipleFramesAndSplitDelimiter() throws {
        var decoder = ConversationSSEDecoder()
        XCTAssertTrue(try decoder.feed(Data("event: a\ndata: 1\n".utf8)).isEmpty)
        let frames = try decoder.feed(Data("\nevent: b\ndata: 2\n\n".utf8))
        XCTAssertEqual(frames.map(\.event), ["a", "b"])
    }

    func testMultilineDataJoinsWithNewline() throws {
        var decoder = ConversationSSEDecoder()
        let frames = try decoder.feed(Data("data: hello\ndata: world\n\n".utf8))
        XCTAssertEqual(String(data: frames[0].data ?? Data(), encoding: .utf8), "hello\nworld")
    }

    func testOptionalSpaceCommentsUnknownFieldsAndMissingColon() throws {
        var decoder = ConversationSSEDecoder()
        let frames = try decoder.feed(Data(": keepalive\nevent: ping\nretry: 1\nid: 7\ndata:x\norphan\n\n".utf8))
        XCTAssertEqual(frames[0].event, "ping")
        XCTAssertEqual(frames[0].id, 7)
        XCTAssertEqual(String(data: frames[0].data ?? Data(), encoding: .utf8), "x")
    }

    func testEventIDs() throws {
        var decoder = ConversationSSEDecoder()
        XCTAssertNil(try decoder.feed(Data("id:\ndata: a\n\n".utf8))[0].id)
        XCTAssertEqual(try decoder.feed(Data("id: 0\ndata: a\n\n".utf8))[0].id, 0)
        XCTAssertEqual(try decoder.feed(Data("id: 9223372036854775807\ndata: a\n\n".utf8))[0].id, Int64.max)
        XCTAssertThrowsError(try decoder.feed(Data("id: -1\ndata: a\n\n".utf8)))
        XCTAssertThrowsError(try decoder.feed(Data("id: 12a\ndata: a\n\n".utf8)))
        XCTAssertThrowsError(try decoder.feed(Data("id: 9223372036854775808\ndata: a\n\n".utf8)))
        var decoder2 = ConversationSSEDecoder()
        var invalid = Data("id: 1".utf8)
        invalid.append(0)
        invalid.append(contentsOf: Data("2\ndata: a\n\n".utf8))
        XCTAssertThrowsError(try decoder2.feed(invalid))
    }

    func testMaximumFrameBytes() throws {
        var decoder = ConversationSSEDecoder()
        let allowed = Data(repeating: 0x41, count: ConversationSSEDecoder.maximumFrameBytes) + Data("\n\n".utf8)
        XCTAssertNoThrow(try decoder.feed(allowed))
        var decoder2 = ConversationSSEDecoder()
        let rejected = Data(repeating: 0x41, count: ConversationSSEDecoder.maximumFrameBytes + 1)
        XCTAssertThrowsError(try decoder2.feed(rejected)) { error in
            XCTAssertEqual(error as? ConversationSSEDecoderError, .frameTooLarge)
        }
    }

    func testFinishDiscardsUnterminatedBytes() throws {
        var decoder = ConversationSSEDecoder()
        XCTAssertTrue(try decoder.feed(Data("event: a\ndata: partial".utf8)).isEmpty)
        decoder.finish()
        XCTAssertTrue(try decoder.feed(Data("\n\n".utf8)).isEmpty)
    }

    func testInvalidUTF8IsProtocolError() {
        var decoder = ConversationSSEDecoder()
        XCTAssertThrowsError(try decoder.feed(Data([0x65, 0x76, 0x65, 0x6E, 0x74, 0x3A, 0x20, 0xFF, 0x0A, 0x0A]))) { error in
            XCTAssertEqual(error as? ConversationSSEDecoderError, .invalidUTF8)
        }
    }
}

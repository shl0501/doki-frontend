import Foundation
import XCTest
@testable import dokilabs

private final class PreferenceProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var savedBodies: [[String: String]] = []
    nonisolated(unsafe) private static var rejectContent = false

    static func reset(rejectContent: Bool = false) {
        lock.lock()
        defer { lock.unlock() }
        savedBodies = []
        self.rejectContent = rejectContent
    }

    static var bodies: [[String: String]] {
        lock.lock()
        defer { lock.unlock() }
        return savedBodies
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        do {
            var data = request.httpBody ?? Data()
            if let stream = request.httpBodyStream {
                stream.open()
                defer { stream.close() }
                var buffer = [UInt8](repeating: 0, count: 1024)
                while stream.hasBytesAvailable {
                    let count = stream.read(&buffer, maxLength: buffer.count)
                    if count <= 0 { break }
                    data.append(buffer, count: count)
                }
            }
            let body = try JSONDecoder().decode([String: String].self, from: data)
            Self.lock.lock()
            Self.savedBodies.append(body)
            let rejected = Self.rejectContent && body["content_locale"] != nil
            Self.lock.unlock()
            let status = request.httpMethod == "PATCH" && body.count == 1 && !rejected ? 200 : 422
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }
}

@MainActor
final class MemberLocaleTests: XCTestCase {
    private func transport(rejectContent: Bool = false) -> URLSession {
        PreferenceProtocol.reset(rejectContent: rejectContent)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [PreferenceProtocol.self]
        return URLSession(configuration: config)
    }

    func testHindiSelectionSavesContentBeforeUIPreference() async throws {
        let session = transport()
        defer { session.invalidateAndCancel() }
        try await MemberAPI.updatePreferences(preferredLocale: "hi-IN", transport: session)
        XCTAssertEqual(PreferenceProtocol.bodies, [["content_locale": "hi"], ["preferred_locale": "hi-IN"]])
    }

    func testExistingLanguagesKeepTheirContentMapping() async throws {
        for (ui, content) in [("ko-KR", "ko"), ("en-US", "en"), ("ja-JP", "ja")] {
            let session = transport()
            defer { session.invalidateAndCancel() }
            try await MemberAPI.updatePreferences(preferredLocale: ui, transport: session)
            XCTAssertEqual(PreferenceProtocol.bodies, [["content_locale": content], ["preferred_locale": ui]])
        }
    }

    func testContentRejectionDoesNotPublishUIPreference() async {
        let session = transport(rejectContent: true)
        defer { session.invalidateAndCancel() }
        do {
            try await MemberAPI.updatePreferences(preferredLocale: "hi-IN", transport: session)
            XCTFail("콘텐츠 언어 저장 실패를 호출자에게 전달해야 한다")
        } catch {
            XCTAssertEqual(PreferenceProtocol.bodies, [["content_locale": "hi"]])
        }
    }

    func testAccountResponseDecodesHindiContentLocale() throws {
        let data = Data(#"{"id":7,"email":null,"nickname":null,"credit_balance":0,"following_count":0,"preferred_locale":"hi-IN","content_locale":"hi"}"#.utf8)
        let me = try JSONDecoder().decode(MemberMe.self, from: data)
        XCTAssertEqual(me.preferredLocale, "hi-IN")
        XCTAssertEqual(me.contentLocale, "hi")
    }
}

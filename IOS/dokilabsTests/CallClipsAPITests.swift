import XCTest
@testable import dokilabs

/// 서버는 요청 단계를 회원이 연 단계까지 내린다(api-svc ADR-0016 §3). 토큰이 없으면
/// 비로그인으로 보고 1단계만 주므로, 통화 클립 조회는 토큰을 실어야 한다.
final class CallClipsAPITests: XCTestCase {
    private var originalToken: String?
    private var originalGuest = false
    private var session: URLSession!

    override func setUp() {
        originalToken = TokenStore.accessToken; originalGuest = TokenStore.isGuest
        KeychainStore.useInMemoryForTests(true)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [CallClipsStubProtocol.self]
        session = URLSession(configuration: config)
    }

    override func tearDown() {
        session.invalidateAndCancel()
        CallClipsStubProtocol.lastRequest = nil
        TokenStore.accessToken = originalToken; TokenStore.isGuest = originalGuest
        KeychainStore.useInMemoryForTests(false)
    }

    func testSendsMemberTokenWithStage() async throws {
        TokenStore.accessToken = "call-clips-test-token"
        TokenStore.isGuest = false

        let clips = try await CallClipsAPI.fetch(characterID: 5, stage: 3, transport: session)

        let request = try XCTUnwrap(CallClipsStubProtocol.lastRequest)
        XCTAssertEqual(request.url?.path, "/api/v1/characters/5/call-clips")
        XCTAssertTrue(request.url?.query?.contains("stage=3") == true)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer call-clips-test-token")
        XCTAssertEqual(clips.stage, 3)
    }

    func testOmitsAuthorizationWithoutToken() async throws {
        TokenStore.accessToken = nil

        _ = try await CallClipsAPI.fetch(characterID: 5, stage: 1, transport: session)

        let request = try XCTUnwrap(CallClipsStubProtocol.lastRequest)
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
    }
}

private final class CallClipsStubProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var lastRequest: URLRequest?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.lastRequest = request
        let stage = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "stage" }?.value ?? "1"
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        let body = #"{"character_id":5,"stage":\#(stage),"idle":{},"speaking":[],"reaction":[],"followup":[]}"#
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

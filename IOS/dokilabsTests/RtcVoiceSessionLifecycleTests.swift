import Foundation
import XCTest
@testable import dokilabs

private final class ConfigBarrierProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var pending: ConfigBarrierProtocol?
    nonisolated(unsafe) static var started: XCTestExpectation?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.pending = self
        Self.started?.fulfill()
    }
    override func stopLoading() {}
    func succeed() {
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(#"{"ice_servers":[]}"#.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    func fail() { client?.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost)) }
}

@MainActor final class RtcVoiceSessionLifecycleTests: XCTestCase {
    func testAsrStartPinsConversationLanguageAndStopOmitsIt() {
        for language in ["ko", "en", "ja", "hi"] {
            XCTAssertEqual(RtcVoiceSession.asrCtrlPayload(true, language: language)["language"], language)
            XCTAssertNil(RtcVoiceSession.asrCtrlPayload(false, language: language)["language"])
        }
        XCTAssertNil(RtcVoiceSession.asrCtrlPayload(true, language: nil)["language"])
        XCTAssertNil(RtcVoiceSession.asrCtrlPayload(true, language: "")["language"])
    }

    func testCloseDuringConfigurationIgnoresLateSuccess() async {
        await closeDuringConfiguration(success: true)
    }

    func testCloseDuringConfigurationIgnoresLateFailure() async {
        await closeDuringConfiguration(success: false)
    }

    private func closeDuringConfiguration(success: Bool) async {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ConfigBarrierProtocol.self]
        let transport = URLSession(configuration: configuration)
        defer { transport.invalidateAndCancel(); ConfigBarrierProtocol.pending = nil }
        let started = expectation(description: "configuration pending")
        ConfigBarrierProtocol.started = started
        let voice = RtcVoiceSession(clientID: "offline-lifecycle", transport: transport)
        let connect = Task { await voice.connect() }
        await fulfillment(of: [started], timeout: 2)
        voice.close()
        XCTAssertEqual(voice.state, "idle")
        if success { ConfigBarrierProtocol.pending?.succeed() }
        else { ConfigBarrierProtocol.pending?.fail() }
        await connect.value
        XCTAssertEqual(voice.state, "idle")
        XCTAssertFalse(voice.isConnected)
        XCTAssertNil(voice.sessionID)
    }

    func testOldFailureCannotTearDownNewConnectionAttempt() async {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ConfigBarrierProtocol.self]
        let transport = URLSession(configuration: configuration)
        defer { transport.invalidateAndCancel(); ConfigBarrierProtocol.pending = nil }
        let firstStarted = expectation(description: "first configuration")
        ConfigBarrierProtocol.started = firstStarted
        let voice = RtcVoiceSession(clientID: "offline-reopen", transport: transport)
        let first = Task { await voice.connect() }
        await fulfillment(of: [firstStarted], timeout: 2)
        let old = ConfigBarrierProtocol.pending
        voice.close()
        let secondStarted = expectation(description: "second configuration")
        ConfigBarrierProtocol.started = secondStarted
        let second = Task { await voice.connect() }
        await fulfillment(of: [secondStarted], timeout: 2)
        let current = ConfigBarrierProtocol.pending
        old?.fail()
        await first.value
        XCTAssertEqual(voice.state, "연결 중")
        // A duplicate connect while config is pending must not start a third request.
        await voice.connect()
        XCTAssertTrue(ConfigBarrierProtocol.pending === current)
        voice.close()
        current?.succeed()
        await second.value
        XCTAssertEqual(voice.state, "idle")
        XCTAssertNil(voice.sessionID)
    }


    func testOldReconnectDoesNotScheduleAgainstNewConnection() async {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ConfigBarrierProtocol.self]
        let transport = URLSession(configuration: configuration)
        defer { transport.invalidateAndCancel(); ConfigBarrierProtocol.pending = nil }
        let initial = expectation(description: "reconnect configuration")
        actor Sleeps {
            var calls = 0
            func next() -> Int { calls += 1; return calls }
        }
        let sleeps = Sleeps()
        let voice = RtcVoiceSession(clientID: "offline-reconnect", transport: transport,
            reconnectSleep: { _ in
                if await sleeps.next() > 1 {
                    try await Task.sleep(nanoseconds: 1_000_000_000)
                }
            })
        ConfigBarrierProtocol.started = initial
        voice.scheduleReconnect()
        await fulfillment(of: [initial], timeout: 2)
        let old = ConfigBarrierProtocol.pending
        voice.close()
        let reopened = expectation(description: "new configuration")
        ConfigBarrierProtocol.started = reopened
        let currentConnect = Task { await voice.connect() }
        await fulfillment(of: [reopened], timeout: 2)
        let current = ConfigBarrierProtocol.pending
        old?.fail()
        try? await Task.sleep(nanoseconds: 100_000_000)
        let sleepCount = await sleeps.calls
        XCTAssertEqual(sleepCount, 1, "stale scheduler created a retry for the new connection")
        XCTAssertEqual(voice.state, "연결 중")
        voice.close()
        current?.succeed()
        await currentConnect.value
    }

}

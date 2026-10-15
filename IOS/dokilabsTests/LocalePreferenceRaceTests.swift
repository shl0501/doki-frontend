import Foundation
import XCTest
@testable import dokilabs

private final class LocaleAccountProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) static var onHeldRequest: (() -> Void)?
    nonisolated(unsafe) private static var releaseHeld: (() -> Void)?
    nonisolated(unsafe) private static var heldKind: String?
    nonisolated(unsafe) private static var account: [String: Any] = [:]
    nonisolated(unsafe) private static var requests: [[String: String]] = []
    nonisolated(unsafe) private static var callLocale: String?
    nonisolated(unsafe) static var rejectNextGET = false
    nonisolated(unsafe) static var rejectNextContent = false
    nonisolated(unsafe) private static var accounts: [String: [String: Any]] = [:]
    nonisolated(unsafe) private static var owners: [(String, [String: String])] = []
    nonisolated(unsafe) static var onPreference: ((String, [String: String]) -> Void)?

    static func reset(ui: String? = nil, hold: String? = nil) {
        lock.lock(); defer { lock.unlock() }
        account = ["id": 7, "email": NSNull(), "nickname": "Member", "credit_balance": 0,
                   "following_count": 0, "preferred_locale": ui as Any? ?? NSNull(), "content_locale": "ko"]
        requests = []; callLocale = nil; heldKind = hold; releaseHeld = nil; onHeldRequest = nil
        accounts = [:]; owners = []; onPreference = nil; rejectNextContent = false; rejectNextGET = false
    }

    static var bodies: [[String: String]] { lock.lock(); defer { lock.unlock() }; return requests }
    static var content: String? { lock.lock(); defer { lock.unlock() }; return account["content_locale"] as? String }
    static var ui: String? { lock.lock(); defer { lock.unlock() }; return account["preferred_locale"] as? String }
    static var pinnedCallLocale: String? { lock.lock(); defer { lock.unlock() }; return callLocale }
    static func registerAccount(token: String, ui: String, content: String) {
        lock.lock(); defer { lock.unlock() }
        var member = account; member["preferred_locale"] = ui; member["content_locale"] = content
        accounts["Bearer " + token] = member
    }
    static func content(for token: String) -> String? {
        lock.lock(); defer { lock.unlock() }; return accounts["Bearer " + token]?["content_locale"] as? String
    }
    static var ownedBodies: [(String, [String: String])] { lock.lock(); defer { lock.unlock() }; return owners }
    static func release() {
        lock.lock(); let callback = releaseHeld; releaseHeld = nil; lock.unlock()
        callback?()
    }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        var data = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open(); defer { stream.close() }
            var buffer = [UInt8](repeating: 0, count: 1024)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count <= 0 { break }
                data.append(buffer, count: count)
            }
        }
        let body = (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
        Self.lock.lock()
        let get = request.httpMethod == "GET"
        let call = request.url!.path.hasSuffix("/calls")
        let owner = request.value(forHTTPHeaderField: "Authorization") ?? ""
        let snapshot = Self.accounts[owner] ?? Self.account
        let rejected = get ? Self.rejectNextGET : !call && body["content_locale"] != nil && Self.rejectNextContent
        if rejected { if get { Self.rejectNextGET = false } else { Self.rejectNextContent = false } }
        if !get && !call { Self.requests.append(body); Self.owners.append((owner, body)) }
        let onPreference = Self.onPreference
        let hold = Self.heldKind == (get ? "get" : body["content_locale"] == "hi" ? "hi" : "")
        if hold { Self.heldKind = nil }
        let respond: () -> Void = { [self] in
            Self.lock.lock()
            let responseObject: [String: Any]
            if get { responseObject = snapshot }
            else if call {
                Self.callLocale = (Self.accounts[owner] ?? Self.account)["content_locale"] as? String
                responseObject = ["call_id": 31, "mission_stage": 0]
            } else {
                if !rejected {
                    if var member = Self.accounts[owner] {
                        body.forEach { member[$0.key] = $0.value }; Self.accounts[owner] = member
                    } else { body.forEach { Self.account[$0.key] = $0.value } }
                }
                responseObject = body
            }
            Self.lock.unlock()
            let response = HTTPURLResponse(url: request.url!, statusCode: rejected ? 503 : 200, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: try! JSONSerialization.data(withJSONObject: responseObject))
            client?.urlProtocolDidFinishLoading(self)
        }
        if hold { Self.releaseHeld = respond }
        let onHeld = Self.onHeldRequest
        Self.lock.unlock()
        if !get && !call { onPreference?(owner, body) }
        if hold { onHeld?() } else { respond() }
    }
}

@MainActor
final class LocalePreferenceRaceTests: XCTestCase {
    private var fixtureToken = ""
    private var originalToken: String?
    private var originalGuest = false
    private var originalLocale = "en-US"
    private var session: URLSession!

    override func setUp() {
        originalToken = TokenStore.accessToken; originalGuest = TokenStore.isGuest; originalLocale = LocaleStore.preferred
        KeychainStore.useInMemoryForTests(true)
        fixtureToken = "native-locale-test-" + UUID().uuidString
        TokenStore.accessToken = fixtureToken; TokenStore.isGuest = false
        LocaleStore.preferred = "en-US"
        LocaleAccountProtocol.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [LocaleAccountProtocol.self]
        session = URLSession(configuration: config)
    }
    override func tearDown() {
        LocaleAccountProtocol.release(); session.invalidateAndCancel()
        TokenStore.accessToken = originalToken; TokenStore.isGuest = originalGuest; LocaleStore.preferred = originalLocale
        KeychainStore.useInMemoryForTests(false)
    }
    private func held(_ kind: String, ui: String? = nil) -> XCTestExpectation {
        LocaleAccountProtocol.reset(ui: ui, hold: kind)
        let ready = expectation(description: "server holds \(kind)")
        LocaleAccountProtocol.onHeldRequest = { ready.fulfill() }
        return ready
    }

    func testDelayedAccountRestoreCannotOverwriteNewJapaneseSelection() async throws {
        let ready = held("get", ui: "hi-IN")
        let restore = Task { await LocaleStore.syncWithServer(transport: session) }
        await fulfillment(of: [ready], timeout: 3)
        LocaleStore.preferred = "ja-JP"
        try await MemberAPI.updatePreferences(preferredLocale: "ja-JP", transport: session)
        LocaleAccountProtocol.release(); _ = await restore.value
        XCTAssertEqual(LocaleStore.preferred, "ja-JP")
        XCTAssertEqual(LocaleAccountProtocol.content, "ja")
        XCTAssertFalse(LocaleAccountProtocol.bodies.contains(["content_locale": "hi"]))
    }

    func testGuestRestoreSavesCurrentHindiContentWithoutAccountUIPreference() async {
        TokenStore.isGuest = true; LocaleStore.preferred = "hi-IN"
        await LocaleStore.syncWithServer(transport: session)
        XCTAssertEqual(LocaleAccountProtocol.content, "hi")
        XCTAssertEqual(LocaleAccountProtocol.bodies, [["content_locale": "hi"]])
    }

    func testGuestSelectionSavesContentWithoutAccountUIPreference() async throws {
        TokenStore.isGuest = true
        try await MemberAPI.updatePreferences(preferredLocale: "hi-IN", transport: session)
        XCTAssertEqual(LocaleAccountProtocol.content, "hi")
        XCTAssertEqual(LocaleAccountProtocol.bodies, [["content_locale": "hi"]])
        XCTAssertEqual(LocaleAccountProtocol.ownedBodies.first?.0, "Bearer " + fixtureToken)
    }

    func testDelayedEarlierSaveCannotWinAgainstLatestSelection() async throws {
        let ready = held("hi")
        let first = Task { try await MemberAPI.updatePreferences(preferredLocale: "hi-IN", transport: session) }
        await fulfillment(of: [ready], timeout: 3)
        let last = Task { try await MemberAPI.updatePreferences(preferredLocale: "ja-JP", transport: session) }
        try await Task.sleep(for: .milliseconds(100))
        LocaleAccountProtocol.release()
        try await first.value; try await last.value
        XCTAssertEqual(LocaleAccountProtocol.content, "ja")
        XCTAssertEqual(LocaleAccountProtocol.ui, "ja-JP")
    }

    func testFreshCallWaitsForHindiContentWrite() async throws {
        TokenStore.isGuest = true; LocaleStore.preferred = "hi-IN"
        let ready = held("hi")
        let save = Task { try await MemberAPI.updatePreferences(preferredLocale: "hi-IN", transport: session) }
        await fulfillment(of: [ready], timeout: 3)
        let call = Task { try await CallSessionAPI.start(characterID: 7, transport: session) }
        try await Task.sleep(for: .milliseconds(100))
        LocaleAccountProtocol.release()
        try await save.value; _ = try await call.value
        XCTAssertEqual(LocaleAccountProtocol.pinnedCallLocale, "hi")
    }

    func testMemberSignInRespectsStoredJapaneseAfterGuestHindiChoice() async {
        TokenStore.isGuest = true; LocaleStore.preferred = "hi-IN"
        await LocaleStore.syncWithServer(transport: session)
        TokenStore.accessToken = "new-member-token"; TokenStore.isGuest = false
        LocaleAccountProtocol.reset(ui: "ja-JP")
        await LocaleStore.syncWithServer(transport: session)
        XCTAssertEqual(LocaleStore.preferred, "ja-JP")
        XCTAssertEqual(LocaleAccountProtocol.content, "ja")
        XCTAssertEqual(LocaleAccountProtocol.bodies, [["content_locale": "ja"]])
    }
    func testFreshCallUsesSavedHindiWhileInitialAccountGETIsDelayed() async throws {
        let ready = held("get", ui: "hi-IN")
        let restore = Task { await LocaleStore.syncWithServer(transport: session) }
        await fulfillment(of: [ready], timeout: 3)
        let call = Task { try await CallSessionAPI.start(characterID: 7, transport: session) }
        try await Task.sleep(for: .milliseconds(100))
        LocaleAccountProtocol.release(); _ = await restore.value; _ = try await call.value
        XCTAssertEqual(LocaleAccountProtocol.pinnedCallLocale, "hi")
    }

    func testFreshCallRetriesFailedPreferenceAfterServerRecovery() async throws {
        TokenStore.isGuest = true; LocaleStore.preferred = "hi-IN"
        LocaleAccountProtocol.rejectNextContent = true
        do {
            try await MemberAPI.updatePreferences(preferredLocale: "hi-IN", transport: session)
            XCTFail("first preference save must fail")
        } catch {}
        _ = try await CallSessionAPI.start(characterID: 7, transport: session)
        XCTAssertEqual(LocaleAccountProtocol.pinnedCallLocale, "hi")
        XCTAssertEqual(LocaleStore.preferred, "hi-IN")
    }

    func testNewAccountWritesDoNotWaitForOldAccountOrReceiveItsQueuedSelection() async throws {
        let ready = held("hi")
        let first = Task { try await MemberAPI.updatePreferences(preferredLocale: "hi-IN", transport: session) }
        await fulfillment(of: [ready], timeout: 3)
        let stale = Task { try await MemberAPI.updatePreferences(preferredLocale: "ja-JP", transport: session) }
        try await Task.sleep(for: .milliseconds(20))
        TokenStore.accessToken = "member-b-token"; LocaleStore.preferred = "en-US"
        LocaleAccountProtocol.registerAccount(token: "member-b-token", ui: "en-US", content: "ko")
        let newAccountSaved = expectation(description: "new account does not wait for account A")
        LocaleAccountProtocol.onPreference = { owner, body in
            if owner == "Bearer member-b-token" && body == ["content_locale": "en"] { newAccountSaved.fulfill() }
        }
        let restore = Task { await LocaleStore.syncWithServer(transport: session) }
        await fulfillment(of: [newAccountSaved], timeout: 1)
        LocaleAccountProtocol.release()
        try await first.value; try await stale.value; _ = await restore.value
        XCTAssertEqual(LocaleAccountProtocol.content(for: "member-b-token"), "en")
        XCTAssertEqual(LocaleAccountProtocol.ownedBodies.filter { $0.0 == "Bearer member-b-token" }.map { $0.1 }, [["content_locale": "en"]])
        XCTAssertEqual(LocaleStore.preferred, "en-US")
    }

    func testFailedAccountReadDoesNotPinDeviceLanguageAndCanRetry() async throws {
        LocaleAccountProtocol.reset(ui: "hi-IN")
        LocaleAccountProtocol.rejectNextGET = true
        do {
            _ = try await CallSessionAPI.start(characterID: 7, transport: session)
            XCTFail("account locale must be read before a new call")
        } catch {}
        XCTAssertNil(LocaleAccountProtocol.pinnedCallLocale)
        _ = try await CallSessionAPI.start(characterID: 7, transport: session)
        XCTAssertEqual(LocaleAccountProtocol.pinnedCallLocale, "hi")
    }

    func testFreshCallContinuesWithLatestChoiceAfterDiscardingOlderAccountGET() async throws {
        let ready = held("get", ui: "hi-IN")
        let restore = Task { await LocaleStore.syncWithServer(transport: session) }
        await fulfillment(of: [ready], timeout: 3)
        LocaleStore.preferred = "ja-JP"
        try await MemberAPI.updatePreferences(preferredLocale: "ja-JP", transport: session)
        let call = Task { try await CallSessionAPI.start(characterID: 7, transport: session) }
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertNil(LocaleAccountProtocol.pinnedCallLocale)
        LocaleAccountProtocol.release(); _ = await restore.value; _ = try await call.value
        XCTAssertEqual(LocaleAccountProtocol.pinnedCallLocale, "ja")
        XCTAssertEqual(LocaleStore.preferred, "ja-JP")
    }

    func testDirectColdStartCreatesInitialRestoreBeforeCallWithoutRootEffect() async throws {
        LocaleAccountProtocol.reset(ui: "hi-IN")
        _ = try await CallSessionAPI.start(characterID: 7, transport: session)
        XCTAssertEqual(LocaleAccountProtocol.pinnedCallLocale, "hi")
        XCTAssertEqual(LocaleStore.preferred, "hi-IN")
    }

}

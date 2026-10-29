import XCTest
@testable import dokilabs

/// 통화 크레딧 계약(2026-10-21): 402 INSUFFICIENT_CREDIT 읽기, 이용권 디코딩, tick 예약, 특별행동 잠금.
@MainActor
final class CallCreditTests: XCTestCase {
    private var originalToken: String?
    private var originalGuest = false
    private var session: URLSession!

    override func setUp() {
        originalToken = TokenStore.accessToken; originalGuest = TokenStore.isGuest
        KeychainStore.useInMemoryForTests(true)
        TokenStore.accessToken = "call-credit-test-" + UUID().uuidString
        TokenStore.isGuest = false
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [CreditStubProtocol.self]
        session = URLSession(configuration: config)
    }

    override func tearDown() {
        session.invalidateAndCancel()
        CreditStubProtocol.reply = nil
        TokenStore.accessToken = originalToken; TokenStore.isGuest = originalGuest
        KeychainStore.useInMemoryForTests(false)
    }

    // MARK: 402 읽기

    func testParsesInsufficientCreditWithAmounts() {
        let body = Data(#"{"detail":{"code":"INSUFFICIENT_CREDIT","message":"부족","required":30,"available":12}}"#.utf8)
        XCTAssertEqual(InsufficientCreditError.parse(status: 402, data: body), InsufficientCreditError(required: 30, available: 12))
    }

    func testIgnoresOtherStatusesAndCodes() {
        let credit = Data(#"{"detail":{"code":"INSUFFICIENT_CREDIT","required":30}}"#.utf8)
        XCTAssertNil(InsufficientCreditError.parse(status: 403, data: credit))
        XCTAssertNil(InsufficientCreditError.parse(status: 402, data: Data(#"{"detail":{"code":"SUBSCRIPTION_REQUIRED"}}"#.utf8)))
        XCTAssertNil(InsufficientCreditError.parse(status: 402, data: Data(#"{"detail":"plain"}"#.utf8)))
        XCTAssertNil(InsufficientCreditError.parse(status: 402, data: Data("not json".utf8)))
    }

    func testParsesNestedStreamErrorShapeWithoutAmounts() {
        let body = Data(#"{"detail":{"error":{"code":"INSUFFICIENT_CREDIT"}}}"#.utf8)
        XCTAssertEqual(InsufficientCreditError.parse(status: 402, data: body), InsufficientCreditError(required: nil, available: nil))
    }

    func testMatchesEveryCreditErrorPath() {
        XCTAssertTrue(InsufficientCreditError.matches(InsufficientCreditError(required: 30, available: 0)))
        XCTAssertTrue(InsufficientCreditError.matches(CallSessionError.insufficientCredit(.init(required: 30, available: 0))))
        XCTAssertTrue(InsufficientCreditError.matches(ConversationStreamAPI.StreamError.server(status: 402, code: "INSUFFICIENT_CREDIT")))
        XCTAssertFalse(InsufficientCreditError.matches(ConversationStreamAPI.StreamError.server(status: 429, code: "INSUFFICIENT_CREDIT")))
        XCTAssertFalse(InsufficientCreditError.matches(CallSessionError.guestLimitReached(limit: 3)))
        XCTAssertFalse(InsufficientCreditError.matches(URLError(.timedOut)))
    }

    func testStreamCreditErrorIsTerminalNotRetried() {
        let error = ConversationStreamAPI.StreamError.server(status: 402, code: "INSUFFICIENT_CREDIT")
        XCTAssertTrue(error.isInsufficientCredit)
        XCTAssertFalse(error.shouldRetryStream)
        XCTAssertFalse(error.isUnavailableHere)
    }

    func testTurnStreamStopsOnFirstCreditRejection() async {
        let transport = RejectingTransport()
        let stream = ConversationTurnStream(transport: transport, sleep: { _ in })
        let request = ConversationTurnRequest(characterRef: "7", message: "hi", clientMessageID: "m1", ttsClientID: nil)
        do {
            _ = try await stream.run(request: request) { _ in }
            XCTFail("402 must surface")
        } catch {
            XCTAssertTrue(InsufficientCreditError.matches(error))
        }
        let posts = await transport.posts
        XCTAssertEqual(posts, 1, "402 는 재시도하지 않는다")
    }

    // MARK: 통화 시작 응답·tick (같은 post 경로라 tick 으로 402 매핑도 본다)

    func testStartDecodesBillingAndToleratesMissingOrBrokenBilling() throws {
        let metered = try JSONDecoder().decode(CallSessionAPI.Session.self, from: Data(
            #"{"call_id":11,"mission_stage":4,"resumed":false,"billing":{"per_minute":30,"billed_until":"2026-10-21T10:01:00.123456+00:00","billed_minutes":1}}"#.utf8
        ))
        XCTAssertEqual(metered.billing?.perMinute, 30)
        XCTAssertEqual(metered.billing?.billedMinutes, 1)
        XCTAssertNotNil(metered.billing?.billedUntil)
        XCTAssertTrue(metered.billing?.isMetered == true)

        let none = try JSONDecoder().decode(CallSessionAPI.Session.self, from: Data(#"{"call_id":12,"billing":null}"#.utf8))
        XCTAssertNil(none.billing)
        let legacy = try JSONDecoder().decode(CallSessionAPI.Session.self, from: Data(#"{"call_id":13}"#.utf8))
        XCTAssertNil(legacy.billing)
        let broken = try JSONDecoder().decode(CallSessionAPI.Session.self, from: Data(#"{"call_id":14,"billing":"oops"}"#.utf8))
        XCTAssertNil(broken.billing)
        XCTAssertEqual(broken.callID, 14)
    }

    func testTickResults() async {
        CreditStubProtocol.reply = (200, #"{"billed_until":"2026-10-21T10:02:00Z","billed_minutes":2,"per_minute":30,"credit_balance":140}"#)
        guard case .billed(let billing, let balance) = await CallSessionAPI.tick(callID: 11, transport: session) else {
            return XCTFail("200 must bill")
        }
        XCTAssertEqual(CreditStubProtocol.lastPath, "/api/v1/calls/11/tick")
        XCTAssertEqual(CreditStubProtocol.lastMethod, "POST")
        XCTAssertEqual(billing.billedMinutes, 2)
        XCTAssertEqual(balance, 140)
        XCTAssertTrue(billing.isMetered)

        CreditStubProtocol.reply = (200, #"{"billed_until":null,"billed_minutes":0,"per_minute":0,"credit_balance":140}"#)
        guard case .billed(let free, _) = await CallSessionAPI.tick(callID: 11, transport: session) else {
            return XCTFail("free tick must succeed")
        }
        XCTAssertFalse(free.isMetered)

        CreditStubProtocol.reply = (402, #"{"detail":{"code":"INSUFFICIENT_CREDIT","required":30,"available":10}}"#)
        let short = await CallSessionAPI.tick(callID: 11, transport: session)
        XCTAssertEqual(short, .insufficient(InsufficientCreditError(required: 30, available: 10)))

        CreditStubProtocol.reply = (503, #"{"detail":"down"}"#)
        let down = await CallSessionAPI.tick(callID: 11, transport: session)
        XCTAssertEqual(down, .failed)
    }

    // MARK: tick 예약

    func testScheduleTicksFiveSecondsBeforeExpiry() {
        let now = Date(timeIntervalSince1970: 1_000)
        let billing = CallBilling(perMinute: 30, billedUntil: now.addingTimeInterval(60), billedMinutes: 1)
        XCTAssertEqual(CallBillingSchedule.nextDelay(for: billing, now: now), 55)
    }

    func testScheduleRetriesEveryFifteenSecondsAfterFailure() {
        let now = Date(timeIntervalSince1970: 1_000)
        let billing = CallBilling(perMinute: 30, billedUntil: now.addingTimeInterval(60), billedMinutes: 1)
        XCTAssertEqual(CallBillingSchedule.nextDelay(for: billing, now: now, lastTickFailed: true), 15)
    }

    func testScheduleNeverSpinsWhenExpiryAlreadyPassed() {
        let now = Date(timeIntervalSince1970: 1_000)
        let late = CallBilling(perMinute: 30, billedUntil: now.addingTimeInterval(-30), billedMinutes: 3)
        XCTAssertEqual(CallBillingSchedule.nextDelay(for: late, now: now), CallBillingSchedule.minimumSeconds)
        let close = CallBilling(perMinute: 30, billedUntil: now.addingTimeInterval(7), billedMinutes: 3)
        XCTAssertEqual(CallBillingSchedule.nextDelay(for: close, now: now), CallBillingSchedule.minimumSeconds)
    }

    func testScheduleSkipsUnmeteredCalls() {
        let now = Date()
        XCTAssertNil(CallBillingSchedule.nextDelay(for: nil, now: now))
        XCTAssertNil(CallBillingSchedule.nextDelay(for: CallBilling(perMinute: 0, billedUntil: now, billedMinutes: 0), now: now))
        XCTAssertNil(CallBillingSchedule.nextDelay(for: CallBilling(perMinute: 30, billedUntil: nil, billedMinutes: 0), now: now))
    }

    // MARK: 통화 목소리 언어 없음(409)

    func testParsesVoiceLanguageUnavailable() {
        let body = Data(#"{"detail":{"code":"VOICE_LANGUAGE_NOT_AVAILABLE","locale":"hi","available":["ko"," ",""]}}"#.utf8)
        guard case .voiceLanguageUnavailable(let locale, let available)? = CallSessionAPI.voiceLanguageUnavailable(status: 409, data: body) else {
            return XCTFail("409 VOICE_LANGUAGE_NOT_AVAILABLE must parse")
        }
        XCTAssertEqual(locale, "hi")
        XCTAssertEqual(available, ["ko"])

        XCTAssertNil(CallSessionAPI.voiceLanguageUnavailable(status: 400, data: body))
        XCTAssertNil(CallSessionAPI.voiceLanguageUnavailable(status: 409, data: Data(#"{"detail":"아직 준비 중"}"#.utf8)))
        XCTAssertNil(CallSessionAPI.voiceLanguageUnavailable(status: 409, data: Data(#"{"detail":{"code":"OTHER"}}"#.utf8)))
        guard case .voiceLanguageUnavailable(let bare, let none)? = CallSessionAPI.voiceLanguageUnavailable(
            status: 409, data: Data(#"{"detail":{"code":"VOICE_LANGUAGE_NOT_AVAILABLE"}}"#.utf8)
        ) else { return XCTFail("missing fields must still parse") }
        XCTAssertEqual(bare, "")
        XCTAssertEqual(none, [])
    }

    func testVoiceLanguageSuggestionPrefersKoreanThenFirstKnown() {
        XCTAssertEqual(CallVoiceLanguage.suggestion(from: ["ja", "ko"])?.appLocale, "ko-KR")
        XCTAssertEqual(CallVoiceLanguage.suggestion(from: ["xx", "ja", "en"])?.appLocale, "ja-JP")
        XCTAssertEqual(CallVoiceLanguage.suggestion(from: ["ES"])?.name, "Español")
        XCTAssertNil(CallVoiceLanguage.suggestion(from: []))
        XCTAssertNil(CallVoiceLanguage.suggestion(from: ["xx"]))
    }

    // MARK: 연결 전 통화 언어 확인(프로필 call_locales)

    func testCallLanguageBlockFromProfileCallLocales() {
        XCTAssertEqual(
            CallVoiceLanguage.block(callLocales: ["ko", "ja"], appLocale: "es-ES"),
            CallLanguageBlock(locale: "es", available: ["ko", "ja"])
        )
        XCTAssertNil(CallVoiceLanguage.block(callLocales: ["ko", "es"], appLocale: "es-ES"))
        XCTAssertNil(CallVoiceLanguage.block(callLocales: [" EN "], appLocale: "en-US"))
        // 빈 목록은 어느 언어로도 못 건다.
        XCTAssertEqual(
            CallVoiceLanguage.block(callLocales: [], appLocale: "ko-KR"),
            CallLanguageBlock(locale: "ko", available: [])
        )
        // 목록이 없으면 막지 않는다(구버전 서버·언어로 막지 않는 캐릭터).
        XCTAssertNil(CallVoiceLanguage.block(callLocales: nil, appLocale: "es-ES"))
    }

    // MARK: 특별행동 잠금

    func testGirlfriendLockDecodesAndUnknownReasonsDoNotBreak() throws {
        let locked = try JSONDecoder().decode(CallActionsResponse.self, from: Data(
            #"{"character_id":5,"count":1,"girlfriend":false,"locked_reason":"girlfriend_required","actions":[{"id":1,"label":"Wave","audience_rating":"ALL","action_category":"aegyo","locked":true,"lock_reason":"girlfriend_required","credit_price":null}]}"#.utf8
        ))
        XCTAssertTrue(locked.isGirlfriendLocked)
        XCTAssertEqual(locked.girlfriend, false)
        XCTAssertTrue(locked.actions[0].isGirlfriendLocked)
        XCTAssertFalse(locked.actions[0].needsPurchase)
        XCTAssertTrue(locked.actions[0].isAvailableInApp)

        let open = try JSONDecoder().decode(CallActionsResponse.self, from: Data(
            #"{"character_id":5,"actions":[{"id":2,"label":"Pose","lock_reason":"some_future_reason","locked":true}]}"#.utf8
        ))
        XCTAssertFalse(open.isGirlfriendLocked)
        XCTAssertNil(open.girlfriend)
        XCTAssertEqual(open.count, 1)
        XCTAssertEqual(open.actions[0].lockReason, "some_future_reason")

        let purchasable = try JSONDecoder().decode(CallAction.self, from: Data(
            #"{"id":3,"label":"Secret","locked":true,"lock_reason":"purchase_required","credit_price":10}"#.utf8
        ))
        XCTAssertTrue(purchasable.needsPurchase)
        XCTAssertEqual(purchasable.creditPrice, 10)
    }

    func testNewCreditStringsAreTranslated() {
        let keys = [
            "크레딧이 부족해요",
            "크레딧이 모두 소진됐어요",
            "충전하기",
            "통화 종료",
            "여자친구가 되면 특별 행동이 열려요",
            "{n} 크레딧",
            "크레딧으로 열면 언제든 다시 볼 수 있어요.",
            "이 언어로는 아직 통화할 수 없어요",
            "{name}은(는) 아직 지금 언어로 말하지 못해요. {lang}(으)로 바꾸면 바로 통화할 수 있어요.",
            "{name}은(는) 아직 지금 언어로 말하지 못해요.",
            "{lang}(으)로 바꾸고 통화하기",
        ]
        for locale in LocaleStore.supported where locale != "ko-KR" {
            for key in keys {
                XCTAssertNotEqual(LocaleStore.text(key, locale: locale), key, "\(locale): \(key)")
            }
        }
    }
}

private actor RejectingTransport: ConversationStreamTransport {
    private(set) var posts = 0

    nonisolated func post(_ request: ConversationTurnRequest) async throws -> ConversationStreamConnection {
        await bump()
        throw ConversationStreamAPI.StreamError.server(status: 402, code: "INSUFFICIENT_CREDIT")
    }

    nonisolated func events(characterRef: String, turnID: String, afterEventID: Int64?) async throws -> ConversationStreamConnection {
        throw URLError(.badServerResponse)
    }

    private func bump() { posts += 1 }
}

private final class CreditStubProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var reply: (Int, String)?
    nonisolated(unsafe) static var lastPath: String?
    nonisolated(unsafe) static var lastMethod: String?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let path = request.url?.path ?? ""
        let isCreditCall = path.hasSuffix("/tick")
        if isCreditCall {
            Self.lastPath = path
            Self.lastMethod = request.httpMethod
        }
        let (status, body) = isCreditCall ? (Self.reply ?? (500, "{}")) : (200, "{}")
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

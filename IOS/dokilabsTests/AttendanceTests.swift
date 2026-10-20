import XCTest
@testable import dokilabs

/// MY 탭 출석 보상(계약 "추가 2"): 응답 읽기, 칸 상태, 출석 POST 결과.
@MainActor
final class AttendanceTests: XCTestCase {
    private var originalToken: String?
    private var originalGuest = false
    private var session: URLSession!

    override func setUp() {
        originalToken = TokenStore.accessToken; originalGuest = TokenStore.isGuest
        KeychainStore.useInMemoryForTests(true)
        TokenStore.accessToken = "attendance-test-" + UUID().uuidString
        TokenStore.isGuest = false
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [AttendanceStubProtocol.self]
        session = URLSession(configuration: config)
    }

    override func tearDown() {
        session.invalidateAndCancel()
        AttendanceStubProtocol.reply = nil
        TokenStore.accessToken = originalToken; TokenStore.isGuest = originalGuest
        KeychainStore.useInMemoryForTests(false)
    }

    func testDecodesStatusAndCellsBeforeCheckIn() throws {
        let status = try JSONDecoder().decode(AttendanceStatus.self, from: Data(
            #"{"enabled":true,"rewards":[10,10,20,20,30,30,50],"checked_today":false,"today_day":3,"today_reward":20,"streak":2,"credit_balance":340}"#.utf8
        ))
        XCTAssertTrue(status.isShowable)
        XCTAssertEqual(status.rewards, [10, 10, 20, 20, 30, 30, 50])
        XCTAssertEqual(status.todayReward, 20)
        XCTAssertEqual(status.creditBalance, 340)
        XCTAssertEqual((1...7).map(status.cell(day:)), [.claimed, .claimed, .today, .upcoming, .upcoming, .upcoming, .upcoming])
    }

    func testCellsAfterCheckInAndAfterBrokenStreak() {
        let done = AttendanceStatus(enabled: true, rewards: [10, 10, 20, 20, 30, 30, 50], checkedToday: true, todayDay: 7, todayReward: 50, streak: 7, creditBalance: nil)
        XCTAssertEqual((1...7).map(done.cell(day:)), Array(repeating: .claimed, count: 7))
        let restarted = AttendanceStatus(enabled: true, rewards: [10, 10, 20, 20, 30, 30, 50], checkedToday: false, todayDay: 1, todayReward: 10, streak: 0, creditBalance: nil)
        XCTAssertEqual(restarted.cell(day: 1), .today)
        XCTAssertEqual(restarted.cell(day: 2), .upcoming)
    }

    func testHiddenWhenDisabledOrEmpty() throws {
        let off = try JSONDecoder().decode(AttendanceStatus.self, from: Data(#"{"enabled":false,"rewards":[10]}"#.utf8))
        XCTAssertFalse(off.isShowable)
        let empty = try JSONDecoder().decode(AttendanceStatus.self, from: Data(#"{"enabled":true,"rewards":[]}"#.utf8))
        XCTAssertFalse(empty.isShowable)
    }

    func testClaimGrantsAndAppliesToStatus() async throws {
        AttendanceStubProtocol.reply = (200, #"{"granted":20,"day":3,"streak":3,"checked_today":true,"already":false,"credit_balance":360}"#)
        let claim = try await AttendanceAPI.claim(transport: session)
        XCTAssertEqual(AttendanceStubProtocol.lastMethod, "POST")
        XCTAssertEqual(AttendanceStubProtocol.lastPath, "/api/v1/members/me/attendance")
        XCTAssertEqual(claim.granted, 20)
        XCTAssertFalse(claim.already)
        XCTAssertEqual(claim.creditBalance, 360)

        let before = AttendanceStatus(enabled: true, rewards: [10, 10, 20, 20, 30, 30, 50], checkedToday: false, todayDay: 3, todayReward: 20, streak: 2, creditBalance: 340)
        let after = before.applying(claim)
        XCTAssertTrue(after.checkedToday)
        XCTAssertEqual(after.streak, 3)
        XCTAssertEqual(after.creditBalance, 360)
        XCTAssertEqual(after.cell(day: 3), .claimed)
    }

    func testSecondClaimSameDayIsAlready() async throws {
        AttendanceStubProtocol.reply = (200, #"{"granted":0,"day":3,"streak":3,"checked_today":true,"already":true,"credit_balance":360}"#)
        let claim = try await AttendanceAPI.claim(transport: session)
        XCTAssertTrue(claim.already)
        XCTAssertEqual(claim.granted, 0)
    }

    func testRejectionsCarryServerCode() async {
        AttendanceStubProtocol.reply = (403, #"{"detail":{"code":"ATTENDANCE_DISABLED"}}"#)
        do {
            _ = try await AttendanceAPI.claim(transport: session)
            XCTFail("403 must throw")
        } catch {
            XCTAssertEqual(error as? AttendanceAPIError, .rejected(code: "ATTENDANCE_DISABLED"))
        }
        AttendanceStubProtocol.reply = (500, "{}")
        do {
            _ = try await AttendanceAPI.status(transport: session)
            XCTFail("500 must throw")
        } catch {
            XCTAssertEqual(error as? AttendanceAPIError, .failed)
        }
    }

    func testStatusGET() async throws {
        AttendanceStubProtocol.reply = (200, #"{"enabled":true,"rewards":[10,10,20,20,30,30,50],"checked_today":true,"today_day":2,"today_reward":10,"streak":2,"credit_balance":220}"#)
        let status = try await AttendanceAPI.status(transport: session)
        XCTAssertEqual(AttendanceStubProtocol.lastMethod, "GET")
        XCTAssertTrue(status.checkedToday)
        XCTAssertEqual(status.todayDay, 2)
    }

    func testAttendanceStringsAreTranslated() {
        let keys = ["출석 체크", "오늘 출석 완료 · 내일 또 만나요", "출석하고 {n}크레딧 받기", "+{n} 크레딧", "{n}일", "{n}일 연속"]
        for locale in LocaleStore.supported where locale != "ko-KR" {
            for key in keys {
                XCTAssertNotEqual(LocaleStore.text(key, locale: locale), key, "\(locale): \(key)")
            }
        }
    }
}

private final class AttendanceStubProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var reply: (Int, String)?
    nonisolated(unsafe) static var lastPath: String?
    nonisolated(unsafe) static var lastMethod: String?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.lastPath = request.url?.path
        Self.lastMethod = request.httpMethod
        let (status, body) = Self.reply ?? (500, "{}")
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

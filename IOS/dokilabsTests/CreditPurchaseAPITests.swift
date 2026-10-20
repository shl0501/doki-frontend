import XCTest
@testable import dokilabs

@MainActor
final class CreditPurchaseAPITests: XCTestCase {
    private let baseURL = URL(string: "https://payments.example.invalid")!
    private let accountToken = UUID(uuidString: "32B59866-1309-4966-A855-5226CB5F0BA5")!

    private func response(_ request: URLRequest, status: Int = 200, json: String) -> (Data, URLResponse) {
        (Data(json.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }

    func testReadinessRequiresBothServerConfigurationAndSalesSwitch() async throws {
        for (enabled, configured, expected) in [(true, true, true), (true, false, false), (false, true, false)] {
            let api = CreditPurchaseAPI(baseURL: baseURL, transport: { request in
                XCTAssertEqual(request.httpMethod, "GET")
                XCTAssertEqual(request.url?.path, "/api/v1/payments/iap/apple/status")
                XCTAssertEqual(request.cachePolicy, .reloadIgnoringLocalCacheData)
                return self.response(request, json: """
                    {"enabled":\(enabled),"configured":\(configured),"app_account_token":"\(self.accountToken.uuidString)"}
                    """)
            }, session: { .init(memberID: 1, accessToken: "test-access", isGuest: false) }, refresh: { _ in })
            let status = try await api.status(memberID: 1)
            XCTAssertEqual(status.canPurchase, expected)
            XCTAssertEqual(status.appAccountToken, accountToken)
        }
    }

    func testGrantTransmitsOnlySignedTransactionAndUsesPurchaseMember() async throws {
        let api = CreditPurchaseAPI(baseURL: baseURL, transport: { request in
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-access")
            XCTAssertEqual(request.value(forHTTPHeaderField: "X-Client-Platform"), "ios")
            let body = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: String]
            XCTAssertEqual(body, ["signed_transaction": "test-signed-transaction"])
            return self.response(request, json: #"{"status":"already_granted","credits_granted":110,"balance":97}"#)
        }, session: { .init(memberID: 1, accessToken: "test-access", isGuest: false) }, refresh: { _ in })
        let grant = try await api.grant(jws: "test-signed-transaction", memberID: 1)
        XCTAssertEqual(grant.balance, 97)
    }

    func testGuestCannotSendAnyPurchaseRequest() async {
        let api = CreditPurchaseAPI(baseURL: baseURL, transport: { _ in
            XCTFail("Guest purchase must not reach the server")
            throw URLError(.badServerResponse)
        }, session: { .init(memberID: 1, accessToken: "guest-access", isGuest: true) }, refresh: { _ in })
        do { _ = try await api.grant(jws: "test-jws", memberID: 1); XCTFail("Guest was accepted") }
        catch { XCTAssertEqual(error as? CreditPurchaseAPI.Failure, .loginRequired) }
    }

    func testAccountSwitchDuringResponseDiscardsOldBalance() async {
        var current = CreditPurchaseAPI.Session(memberID: 1, accessToken: "first-access", isGuest: false)
        let api = CreditPurchaseAPI(baseURL: baseURL, transport: { request in
            current = .init(memberID: 2, accessToken: "second-access", isGuest: false)
            return self.response(request, json: #"{"status":"granted","credits_granted":110,"balance":110}"#)
        }, session: { current }, refresh: { _ in XCTFail("Changed member must not refresh") })
        do { _ = try await api.grant(jws: "test-jws", memberID: 1); XCTFail("Old balance returned") }
        catch { XCTAssertEqual(error as? CreditPurchaseAPI.Failure, .sessionChanged) }
    }

    func testExpiredTokenRefreshesOnceForSameMember() async throws {
        var token = "expired"
        var calls = 0
        var refreshes = 0
        let api = CreditPurchaseAPI(baseURL: baseURL, transport: { request in
            calls += 1
            if calls == 1 { return self.response(request, status: 401, json: "{}") }
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer renewed")
            return self.response(request, json: #"{"status":"granted","credits_granted":110,"balance":110}"#)
        }, session: { .init(memberID: 1, accessToken: token, isGuest: false) }, refresh: { original in
            XCTAssertEqual(original, "expired")
            refreshes += 1
            token = "renewed"
        })
        _ = try await api.grant(jws: "test-jws", memberID: 1)
        XCTAssertEqual(calls, 2)
        XCTAssertEqual(refreshes, 1)
    }

    func testRefreshCannotReplayToNewMember() async {
        var current = CreditPurchaseAPI.Session(memberID: 1, accessToken: "old", isGuest: false)
        var calls = 0
        let api = CreditPurchaseAPI(baseURL: baseURL, transport: { request in
            calls += 1
            return self.response(request, status: 401, json: "{}")
        }, session: { current }, refresh: { _ in current = .init(memberID: 2, accessToken: "new", isGuest: false) })
        do { _ = try await api.grant(jws: "test-jws", memberID: 1); XCTFail("New member received a replay") }
        catch { XCTAssertEqual(error as? CreditPurchaseAPI.Failure, .sessionChanged) }
        XCTAssertEqual(calls, 1)
    }

    func testRetryStopsAfterSecondUnauthorizedResponse() async {
        var calls = 0
        var refreshes = 0
        let api = CreditPurchaseAPI(baseURL: baseURL, transport: { request in
            calls += 1
            return self.response(request, status: 401, json: "{}")
        }, session: { .init(memberID: 1, accessToken: "test-access", isGuest: false) }, refresh: { _ in refreshes += 1 })
        do { _ = try await api.grant(jws: "test-jws", memberID: 1); XCTFail("Invalid token accepted") }
        catch { XCTAssertEqual(error as? CreditPurchaseAPI.Failure, .server(code: "HTTP_401")) }
        XCTAssertEqual(calls, 2)
        XCTAssertEqual(refreshes, 1)
    }

    func testUnavailableOrUnknownGrantDoesNotConfirmDelivery() async {
        for (code, json) in [(503, #"{"detail":{"code":"IAP_NOT_CONFIGURED"}}"#),
                            (200, #"{"status":"pending","credits_granted":110,"balance":110}"#),
                            (200, #"{"status":"granted","credits_granted":0,"balance":110}"#)] {
            let api = CreditPurchaseAPI(baseURL: baseURL, transport: { request in
                self.response(request, status: code, json: json)
            }, session: { .init(memberID: 1, accessToken: "test-access", isGuest: false) }, refresh: { _ in })
            do { _ = try await api.grant(jws: "test-jws", memberID: 1); XCTFail("Unconfirmed grant accepted") }
            catch { XCTAssertNotNil(error as? CreditPurchaseAPI.Failure) }
        }
    }
}

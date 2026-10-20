import XCTest
@testable import dokilabs

/// 앱 안 본인인증(KCP WebView): 서버 페이지가 가는 두 주소를 앱이 가로채는 규칙.
final class IdentityVerificationRouteTests: XCTestCase {
    private let api = URL(string: "https://dev.dokilabs.com")!
    private let id = "identity0123456789abcdef0123456789abcdef"

    func testPageAndStartURLsLiveOnTheAPIHost() {
        XCTAssertEqual(
            IdentityVerificationRoute.pageURL(apiBase: api).absoluteString,
            "https://dev.dokilabs.com/api/v1/identity/app-verify"
        )
        XCTAssertEqual(
            IdentityVerificationRoute.startURL(id: id, apiBase: api).absoluteString,
            "https://dev.dokilabs.com/api/v1/identity/app-verify?start=\(id)"
        )
        XCTAssertEqual(
            IdentityVerificationRoute.pageURL(apiBase: URL(string: "http://127.0.0.1:8000/")!).absoluteString,
            "http://127.0.0.1:8000/api/v1/identity/app-verify"
        )
    }

    func testConsentAddressIsInterceptedWithTheID() {
        let url = URL(string: "https://dev.dokilabs.com/api/v1/identity/app-verify/consent?identityVerificationId=\(id)")!
        XCTAssertEqual(IdentityVerificationRoute.classify(url, apiBase: api), .consent(id: id))

        let bad = URL(string: "https://dev.dokilabs.com/api/v1/identity/app-verify/consent?identityVerificationId=iv_bad-id")!
        XCTAssertEqual(IdentityVerificationRoute.classify(bad, apiBase: api), .done(id: nil, code: "INVALID_ID", message: nil))
    }

    func testDoneAddressCarriesThePortOneResult() {
        let ok = URL(string: "https://dev.dokilabs.com/api/v1/identity/app-verify/done?identityVerificationId=\(id)")!
        XCTAssertEqual(IdentityVerificationRoute.classify(ok, apiBase: api), .done(id: id, code: nil, message: nil))

        let failed = URL(string: "https://dev.dokilabs.com/api/v1/identity/app-verify/done?identityVerificationId=\(id)&code=IDENTITY_VERIFICATION_FAILED&message=%EC%B7%A8%EC%86%8C")!
        XCTAssertEqual(
            IdentityVerificationRoute.classify(failed, apiBase: api),
            .done(id: id, code: "IDENTITY_VERIFICATION_FAILED", message: "취소")
        )
    }

    func testSamePathOnAnotherHostIsNotOurs() {
        let url = URL(string: "https://evil.example.com/api/v1/identity/app-verify/done?identityVerificationId=\(id)")!
        XCTAssertEqual(IdentityVerificationRoute.classify(url, apiBase: api), .load)
    }

    func testPortOneAndKCPPagesLoadInTheWebView() {
        XCTAssertEqual(IdentityVerificationRoute.classify(URL(string: "https://cert.kcp.co.kr/kcp_cert/cert_view.jsp")!, apiBase: api), .load)
        XCTAssertEqual(IdentityVerificationRoute.classify(URL(string: "about:blank")!, apiBase: api), .load)
        XCTAssertEqual(IdentityVerificationRoute.classify(IdentityVerificationRoute.startURL(id: id, apiBase: api), apiBase: api), .load)
    }

    func testCarrierAndPassAppSchemesLeaveTheWebView() {
        let pass = URL(string: "tauthlink://auth?x=1")!
        XCTAssertEqual(IdentityVerificationRoute.classify(pass, apiBase: api), .external(pass))
    }

    func testVerifyFailureMessages() {
        XCTAssertEqual(
            IdentityAPI.Failure(status: 400, detail: "본인인증 정보를 확인하지 못했습니다.").message,
            "본인인증 정보를 확인하지 못했습니다."
        )
        XCTAssertFalse(IdentityAPI.Failure(status: 409, detail: nil).message.isEmpty)
    }

    func testOutcomeMessages() {
        XCTAssertNil(IdentityVerificationOutcome.cancelled.message)
        XCTAssertEqual(IdentityVerificationOutcome.failed("x").message, "x")
        XCTAssertNotNil(IdentityVerificationOutcome.verified(isAdult: true, bonusCredits: 0).message)
    }
}

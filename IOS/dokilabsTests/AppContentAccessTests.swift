import XCTest
@testable import dokilabs

final class AppContentAccessTests: XCTestCase {
    func testMixedServerResponseDoesNotExposeAdultOrWebOnlyActions() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AppActionURLProtocol.self]
        let transport = URLSession(configuration: configuration)
        defer { transport.invalidateAndCancel() }

        // ios.private_actions_enabled 꺼짐(기본) — 스페셜 탭 항목은 걸러진다(#97).
        let actions = try await CallActionAPI.fetch(characterID: 5, stage: 2, transport: transport, privateActionsEnabled: false)
        XCTAssertEqual(actions.map(\.id), [1, 2])
        XCTAssertEqual(actions[0].videoURL?.host, "example.invalid")
        XCTAssertEqual(actions[1].lockReason, "purchase_required")
    }

    func testSpecialTabActionsAppearOnlyWhenRemoteSwitchIsOn() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AppActionURLProtocol.self]
        let transport = URLSession(configuration: configuration)
        defer { transport.invalidateAndCancel() }

        // 켜짐 — 스페셜 탭 항목(4)은 보이고, 성인(3)·mature(5)·모르는 등급(6)은 여전히 막힌다.
        let actions = try await CallActionAPI.fetch(characterID: 5, stage: 2, transport: transport, privateActionsEnabled: true)
        XCTAssertEqual(actions.map(\.id), [1, 2, 4])
        XCTAssertEqual(actions[2].actionCategory.id, "private")

        let lockedSpecial = try JSONDecoder().decode(CallAction.self, from: Data(
            #"{"id":7,"label":"Secret","audience_rating":"ALL","action_category":"private","access_tier":"paid","locked":true,"lock_reason":"purchase_required","credit_price":10,"asset_ref":"secret"}"#.utf8
        ))
        XCTAssertFalse(lockedSpecial.isAvailableInApp(privateActionsEnabled: false))
        XCTAssertTrue(lockedSpecial.isAvailableInApp(privateActionsEnabled: true))
        XCTAssertTrue(lockedSpecial.needsPurchase)
        XCTAssertEqual(lockedSpecial.creditPrice, 10)

        let mature = try JSONDecoder().decode(CallAction.self, from: Data(#"{"id":8,"label":"M","category":"mature"}"#.utf8))
        XCTAssertFalse(mature.isAvailableInApp(privateActionsEnabled: true))
    }

    func testLegacyGeneralActionsRemainAvailableButExplicitUnknownRatingsDoNot() throws {
        func action(_ extra: String) throws -> CallAction {
            try JSONDecoder().decode(CallAction.self, from: Data("{\"id\":1,\"label\":\"Pose\"\(extra)}".utf8))
        }
        XCTAssertTrue(try action("").isAvailableInApp)
        XCTAssertTrue(try action(",\"audience_rating\":\" all \",\"action_category\":\"allure\"").isAvailableInApp)
        XCTAssertFalse(try action(",\"audience_rating\":\" ADULT \",\"owned\":true,\"locked\":false").isAvailableInApp)
        XCTAssertFalse(try action(",\"audience_rating\":\"NEW_RATING\"").isAvailableInApp)
        XCTAssertFalse(try action(",\"category\":\" Mature \"").isAvailableInApp)
        XCTAssertFalse(try action(",\"lock_reason\":\"identity_verification_required\"").isAvailableInApp)
    }

    func testOwnedAdultActionCannotBypassPurchaseRestriction() async throws {
        let action = try JSONDecoder().decode(CallAction.self, from: Data(#"{"id":9,"label":"Restricted","audience_rating":"ADULT","owned":true,"locked":false,"asset_ref":"restricted","credit_price":10,"url":"https://example.invalid/clip.mp4"}"#.utf8))
        do {
            _ = try await CallActionAPI.purchase(characterID: 5, action: action)
            XCTFail("A restricted action must fail before any purchase request")
        } catch let error as CallActionAPIError {
            XCTAssertEqual(error.code, "PLATFORM_RESTRICTED")
        }
    }

    func testRemoteCategoriesKeepFourTabsButDoNotExposePrivateActions() {
        let candidates = ["private", "allure", "new_category", "aegyo", "allure", "mature"].map {
            CallActionCategory(id: $0, titles: ["ko": $0], descriptions: [:])
        }
        XCTAssertEqual(CallActionCategory.appCategories(from: candidates).map(\.id), ["aegyo", "touch", "allure", "private"])
        let onlyWeb = candidates.filter { ["private", "mature"].contains($0.id) }
        XCTAssertEqual(CallActionCategory.appCategories(from: onlyWeb).map(\.id), ["aegyo", "touch", "allure", "private"])
        XCTAssertEqual(CallActionCategory.resolve(actionCategory: "private", legacyCategory: nil, clipKey: "", in: onlyWeb).id, "private")
    }

    func testRestrictedMessageIsTranslatedForAllAppLanguages() {
        for locale in LocaleStore.supported.filter({ $0 != "ko-KR" }) {
            let key = "이 콘텐츠는 앱에서 이용할 수 없어요."
            XCTAssertNotEqual(LocaleStore.text(key, locale: locale), key)
        }
    }
}

private final class AppActionURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Client-Platform"), "ios")
        XCTAssertEqual(request.url?.path, "/api/v1/characters/5/special-clips")
        XCTAssertTrue(request.url?.query?.contains("stage=2") == true)
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        let body = #"{"character_id":5,"count":6,"actions":[{"id":1,"label":"Wave","audience_rating":"ALL","action_category":"aegyo","url":"https://example.invalid/wave.mp4"},{"id":2,"label":"Pose","audience_rating":"ALL","action_category":"allure","locked":true,"lock_reason":"purchase_required","access_tier":"paid"},{"id":3,"label":"Adult","audience_rating":"ADULT","action_category":"allure","owned":true,"url":"https://example.invalid/adult.mp4"},{"id":4,"label":"Private","audience_rating":"ALL","action_category":"private"},{"id":5,"label":"Mature","category":"mature"},{"id":6,"label":"Unknown","audience_rating":"FUTURE"}]}"#
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

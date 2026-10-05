import XCTest
@testable import dokilabs

/// 서버 app_config 로 옮긴 값들이 키가 없거나 깨졌을 때 예전 상수로 떨어지는지.
final class RemoteConfigDrivenTests: XCTestCase {

    // MARK: - voice.gate

    func testVoiceGateTuningFallsBackToConstantsWhenEmpty() {
        XCTAssertEqual(VoiceGateTuning(json: ""), VoiceGateTuning())
        XCTAssertEqual(VoiceGateTuning(json: "not json"), VoiceGateTuning())
    }

    func testVoiceGateTuningReadsFieldsAndKeepsInvalidOnesAtDefault() {
        let tuning = VoiceGateTuning(json: """
        {"open_level":500,"open_level_speaking":"loud","silence_close_ms":1500,
         "min_speech_ms":-1,"max_speech_ms":30000}
        """)
        XCTAssertEqual(tuning.openLevel, 500)
        XCTAssertEqual(tuning.openLevelSpeaking, 1800)   // 타입이 틀림 → 기본값
        XCTAssertEqual(tuning.silenceToClose, 1.5, accuracy: 0.0001)
        XCTAssertEqual(tuning.minSpeech, 0.20, accuracy: 0.0001)   // 0 이하 → 기본값
        XCTAssertEqual(tuning.maxSpeech, 30, accuracy: 0.0001)
        XCTAssertEqual(tuning.noiseFloor, 180)   // 빠짐 → 기본값
    }

    // MARK: - action.categories

    private let serverList: [CallActionCategory] = [
        CallActionCategory(id: "allure", titles: ["ko": "포즈"], descriptions: [:]),
        CallActionCategory(id: "aegyo", titles: ["ko": "애교"], descriptions: [:]),
    ]

    func testServerActionCategoryWinsAndUnknownGoesToFirstTab() {
        let known = CallActionCategory.resolve(
            actionCategory: "aegyo", legacyCategory: "sexy", clipKey: "hair_flip", in: serverList
        )
        XCTAssertEqual(known.id, "aegyo")

        let unknown = CallActionCategory.resolve(
            actionCategory: "brand_new", legacyCategory: nil, clipKey: "", in: serverList
        )
        XCTAssertEqual(unknown.id, "allure")
    }

    func testClipKeyFallbackOnlyWhenServerSendsNothing() {
        let guessed = CallActionCategory.resolve(
            actionCategory: nil, legacyCategory: nil, clipKey: "cheek_poke", in: CallActionCategory.builtIn
        )
        XCTAssertEqual(guessed.id, "touch")

        let alias = CallActionCategory.resolve(
            actionCategory: "", legacyCategory: "sexy", clipKey: "", in: CallActionCategory.builtIn
        )
        XCTAssertEqual(alias.id, "allure")
    }

    func testBuiltInCategoriesMatchTodaysTabs() {
        XCTAssertEqual(CallActionCategory.builtIn.map(\.id), ["aegyo", "touch", "allure", "private"])
        XCTAssertEqual(CallActionCategory.builtIn.map { $0.titles["ko"] }, ["애교", "장난", "포즈", "스페셜"])
    }

    // MARK: - 유료 콘텐츠

    func testPaidOfferNeedsAllServerFields() {
        XCTAssertNotNil(PaidOffer(isPaid: true, locked: true, productID: 3, priceVersion: 1, price: 30))
        XCTAssertNil(PaidOffer(isPaid: true, locked: false, productID: 3, priceVersion: 1, price: 30))
        XCTAssertNil(PaidOffer(isPaid: false, locked: true, productID: 3, priceVersion: 1, price: 30))
        XCTAssertNil(PaidOffer(isPaid: true, locked: true, productID: nil, priceVersion: 1, price: 30))
        XCTAssertNil(PaidOffer(isPaid: true, locked: true, productID: 3, priceVersion: nil, price: 30))
        XCTAssertNil(PaidOffer(isPaid: true, locked: true, productID: 3, priceVersion: 1, price: 0))
    }

    func testShortsItemDecodesPaidFields() throws {
        let json = """
        {"id":7,"character_id":2,"is_paid":true,"locked":true,"product_id":11,
         "price_version":2,"unlock_cost":40,"thumbnail_url":"https://x/blur.jpg"}
        """
        let item = try JSONDecoder().decode(ShortsFeedItem.self, from: Data(json.utf8))
        XCTAssertEqual(item.paidOffer, PaidOffer(isPaid: true, locked: true, productID: 11, priceVersion: 2, price: 40))
    }

    func testPurchaseFailureMapping() {
        func body(_ detail: String) -> Data { Data("{\"detail\":\(detail)}".utf8) }
        XCTAssertEqual(
            PaidContentAPI.failure(status: 402, body: body(#"{"code":"INSUFFICIENT_CREDIT","required":40,"available":12}"#)),
            .insufficient(available: 12)
        )
        XCTAssertEqual(PaidContentAPI.failure(status: 403, body: body(#"{"code":"IDENTITY_VERIFICATION_REQUIRED"}"#)), .verify)
        XCTAssertEqual(PaidContentAPI.failure(status: 403, body: body(#"{"code":"ADULT_REQUIRED"}"#)), .minor)
        XCTAssertEqual(PaidContentAPI.failure(status: 409, body: body(#"{"code":"PRICE_CHANGED"}"#)), .priceChanged)
        XCTAssertEqual(PaidContentAPI.failure(status: 401, body: Data()), .login)
    }
}

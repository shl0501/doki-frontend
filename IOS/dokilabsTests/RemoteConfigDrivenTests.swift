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

    // MARK: - call.video_rate

    func testCallVideoRateResolvesCharacterThenDefaultThenNil() {
        let json = #"{"default": 1.25, "characters": {"12": 1.1, "9": 3.0, "7": "fast"}}"#
        XCTAssertEqual(CallVideoRate.resolve(json: json, characterID: "12"), 1.1)
        XCTAssertEqual(CallVideoRate.resolve(json: json, characterID: "9"), 1.25)   // 범위 밖 → default
        XCTAssertEqual(CallVideoRate.resolve(json: json, characterID: "7"), 1.25)   // 숫자 아님 → default
        XCTAssertEqual(CallVideoRate.resolve(json: json, characterID: "3"), 1.25)
        XCTAssertNil(CallVideoRate.resolve(json: #"{"default": 0.2}"#, characterID: "3"))
        XCTAssertNil(CallVideoRate.resolve(json: #"{"default": true}"#, characterID: "3"))
        XCTAssertNil(CallVideoRate.resolve(json: "", characterID: "3"))
        XCTAssertNil(CallVideoRate.resolve(json: "not json", characterID: "3"))
    }

    func testCallVideoRateStageKeyBeatsCharacterKey() {
        let json = #"{"default": 1.25, "characters": {"5": 1.1, "5:2": 1.6, "5:3": 9}}"#
        XCTAssertEqual(CallVideoRate.resolve(json: json, characterID: "5", stage: 2), 1.6)
        XCTAssertEqual(CallVideoRate.resolve(json: json, characterID: "5", stage: 3), 1.1)   // 범위 밖 → 캐릭터 값
        XCTAssertEqual(CallVideoRate.resolve(json: json, characterID: "5", stage: 1), 1.1)   // 단계 키 없음 → 캐릭터 값
        XCTAssertEqual(CallVideoRate.resolve(json: json, characterID: "5", stage: nil), 1.1) // 단계 모름 → 캐릭터 값
        XCTAssertEqual(CallVideoRate.resolve(json: json, characterID: "8", stage: 2), 1.25)  // → default
        XCTAssertEqual(CallVideoRate.resolve(json: #"{"characters": {"8:2": 0.8}}"#, characterID: "8", stage: 2), 0.8)
        XCTAssertNil(CallVideoRate.resolve(json: #"{"characters": {"8:2": 0.8}}"#, characterID: "8", stage: 1))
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
        XCTAssertEqual(unknown.id, "aegyo")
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
        XCTAssertEqual(CallActionCategory.builtIn.map { $0.titles["ko"] }, ["애교", "상호작용", "매력", "스페셜"])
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

import CoreImage
import XCTest
@testable import dokilabs

/// 통화 카메라 관찰: 턴 버퍼, 관찰 계약 v1 매핑, 요청 몸통.
final class ObservationBufferTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_000_000)

    private func state(_ key: String, at seconds: TimeInterval, duration: TimeInterval = 1) -> ObservationItem {
        ObservationItem(internalKey: key, duration: duration, observedAt: t0.addingTimeInterval(seconds), kind: .state)
    }

    private func event(_ key: String, at seconds: TimeInterval) -> ObservationItem {
        ObservationItem(internalKey: key, duration: 0, observedAt: t0.addingTimeInterval(seconds), kind: .event)
    }

    func testSameKeyIsMergedIntoOneItemWithLatestTimeAndLongestDuration() {
        var buffer = ObservationBuffer()
        buffer.ingest(state("imp-smile", at: 0, duration: 0.7))
        buffer.ingest(state("imp-smile", at: 0.5, duration: 1.2))
        buffer.ingest(state("imp-smile", at: 1.0, duration: 1.7))
        let drained = buffer.drainForTurn(now: t0.addingTimeInterval(1.0))
        XCTAssertEqual(drained.count, 1)
        XCTAssertEqual(drained.first?.item.duration, 1.7)
        XCTAssertEqual(drained.first?.ago, 0)
    }

    func testItemsLastSeenMoreThanTwentySecondsAgoAreDropped() {
        var buffer = ObservationBuffer()
        buffer.ingest(state("imp-smile", at: 0))
        buffer.ingest(event("nod", at: 5))
        let drained = buffer.drainForTurn(now: t0.addingTimeInterval(21))
        XCTAssertEqual(drained.map(\.item.internalKey), ["nod"])
        XCTAssertEqual(drained.first?.ago ?? 0, 16, accuracy: 0.001)
    }

    func testEventIsSentOnlyOnceEvenIfStillShownAfterTheTurn() {
        var buffer = ObservationBuffer()
        buffer.ingest(event("nod", at: 0))
        XCTAssertEqual(buffer.drainForTurn(now: t0.addingTimeInterval(0.2)).count, 1)
        // 엔진은 끄덕임을 2초 동안 띄워 둔다. 같은 일(끊기지 않음)이면 다음 턴에 다시 싣지 않는다.
        buffer.ingest(event("nod", at: 0.5))
        buffer.ingest(event("nod", at: 1.0))
        XCTAssertTrue(buffer.drainForTurn(now: t0.addingTimeInterval(3)).isEmpty)
        // 한참 뒤에 새로 끄덕이면 새 일이다.
        buffer.ingest(event("nod", at: 10))
        XCTAssertEqual(buffer.drainForTurn(now: t0.addingTimeInterval(10.5)).count, 1)
    }

    func testStateStillOnIsResentAsRepeatAndEndedStateOnlyOnce() {
        var buffer = ObservationBuffer()
        buffer.ingest(state("imp-smile", at: 0))
        let first = buffer.drainForTurn(now: t0.addingTimeInterval(0.3))
        XCTAssertEqual(first.first?.repeated, false)

        // 계속 웃고 있다 → 다음 턴에도 싣고 repeat 표시.
        buffer.ingest(state("imp-smile", at: 1, duration: 2))
        buffer.ingest(state("imp-smile", at: 2, duration: 3))
        let second = buffer.drainForTurn(now: t0.addingTimeInterval(2.2))
        XCTAssertEqual(second.first?.repeated, true)

        // 웃음이 끝났다(마지막 2초) → 끝난 상태로 한 번 싣는다.
        let third = buffer.drainForTurn(now: t0.addingTimeInterval(7))
        XCTAssertEqual(third.count, 1)
        XCTAssertEqual(third.first?.repeated, false)
        XCTAssertEqual(third.first?.ago ?? 0, 5, accuracy: 0.001)

        // 끝난 뒤 이미 보냈으니 다시 싣지 않는다.
        XCTAssertTrue(buffer.drainForTurn(now: t0.addingTimeInterval(9)).isEmpty)
    }

    func testDrainOrdersMostRecentFirstAndResetClearsEverything() {
        var buffer = ObservationBuffer()
        buffer.ingest(state("tilt", at: 0))
        buffer.ingest(state("imp-smile", at: 3))
        let drained = buffer.drainForTurn(now: t0.addingTimeInterval(4))
        XCTAssertEqual(drained.map(\.item.internalKey), ["imp-smile", "tilt"])

        buffer.ingest(state("imp-smile", at: 5))
        buffer.reset()
        XCTAssertTrue(buffer.isEmpty)
        XCTAssertTrue(buffer.drainForTurn(now: t0.addingTimeInterval(5)).isEmpty)
    }
}

final class ObservationContractTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 2_000_000)

    private func drained(
        _ key: String,
        ago: TimeInterval = 0,
        duration: TimeInterval = 1,
        kind: ObservationItem.Kind = .state,
        detail: TrackerDetail = TrackerDetail(),
        repeated: Bool = false
    ) -> DrainedObservation {
        DrainedObservation(
            item: ObservationItem(internalKey: key, duration: duration, observedAt: now, kind: kind, detail: detail),
            ago: ago,
            repeated: repeated
        )
    }

    private func items(_ payload: ObservationPayload?) throws -> [[String: Any]] {
        let object = try XCTUnwrap(payload?.jsonObject as? [String: Any])
        XCTAssertEqual(object["v"] as? Int, 1)
        return try XCTUnwrap(object["items"] as? [[String: Any]])
    }

    func testInternalKeysMapToPublicKeysWithWireFields() throws {
        var returned = TrackerDetail()
        returned.gapSeconds = 12
        returned.count = 2
        var weakSmile = TrackerDetail()
        weakSmile.weak = true
        let payload = ObservationContract.payload(camera: .on, drained: [
            drained("imp-smile", ago: 0, duration: 2.44, detail: weakSmile, repeated: true),
            drained("nod", ago: 3.21, duration: 0, kind: .event),
            drained("returned", ago: 8.5, duration: 0, kind: .event, detail: returned),
        ])
        let list = try items(payload)
        let byKey = Dictionary(uniqueKeysWithValues: list.map { ($0["key"] as! String, $0) })
        XCTAssertEqual(Set(byKey.keys), ["face.smile", "head.nod", "presence.returned"])
        XCTAssertEqual((byKey["face.smile"]?["for_s"] as? NSNumber)?.doubleValue, 2.4)
        XCTAssertEqual(byKey["face.smile"]?["weak"] as? Bool, true)
        XCTAssertEqual(byKey["face.smile"]?["repeat"] as? Bool, true)
        XCTAssertEqual((byKey["head.nod"]?["ago_s"] as? NSNumber)?.doubleValue, 3.2)
        XCTAssertNil(byKey["head.nod"]?["for_s"], "사건에는 지속시간이 없다")
        XCTAssertEqual(byKey["presence.returned"]?["gap_s"] as? Int, 12)
        XCTAssertEqual(byKey["presence.returned"]?["count_5m"] as? Int, 2)
        let object = try XCTUnwrap(payload?.jsonObject as? [String: Any])
        XCTAssertEqual(object["camera"] as? String, "on")
    }

    func testHandItemsComeFromHandStructNotKeyString() throws {
        var thumbs = TrackerDetail()
        // 열쇠 문자열은 일부러 엉뚱하게 둔다 — 매핑은 구조체만 본다.
        thumbs.hand = HandDetail(shape: "hand_raised", side: "오른손", place: "코·입", waving: false)
        var visible = TrackerDetail()
        visible.hand = HandDetail(shape: nil, side: "", place: "몸 앞", waving: false)
        var wave = TrackerDetail()
        wave.hand = HandDetail(shape: nil, side: "왼손", place: "얼굴 옆", waving: true)
        wave.count = 3
        let list = try items(ObservationContract.payload(camera: .on, drained: [
            drained("hand-xyz", detail: thumbs),
            drained("hand-h1-f01000-몸 앞", detail: visible),
            drained("hand-wave-왼손", duration: 0, kind: .event, detail: wave),
        ]))
        let palm = try XCTUnwrap(list.first { $0["key"] as? String == "hand.open_palm" })
        XCTAssertEqual(palm["side"] as? String, "right")
        XCTAssertEqual(palm["where"] as? String, "on_mouth")
        let shown = try XCTUnwrap(list.first { $0["key"] as? String == "hand.visible" })
        XCTAssertNil(shown["side"], "좌우를 모르면 싣지 않는다")
        XCTAssertEqual(shown["where"] as? String, "in_front_of_body")
        let waved = try XCTUnwrap(list.first { $0["key"] as? String == "hand.wave" })
        XCTAssertEqual(waved["side"] as? String, "left")
        XCTAssertEqual(waved["count_5m"] as? Int, 3)
        XCTAssertNil(waved["for_s"])
    }

    func testKeysOutsideTheContractAreNotSent() throws {
        let list = try items(ObservationContract.payload(camera: .on, drained: [
            drained("late-night"),
            drained("snd-baby-cry", kind: .event),
            drained("animal-bird"),
            drained("imp-smile"),
        ]))
        XCTAssertEqual(list.map { $0["key"] as? String }, ["face.smile"])
    }

    func testCameraOffOrDeniedOmitsObservation() {
        XCTAssertNil(ObservationContract.payload(camera: .off, drained: [drained("imp-smile")]))
        XCTAssertNil(ObservationContract.payload(camera: .denied, drained: [drained("imp-smile")]))
    }

    func testMultiplePeopleSendsOnlyThatStatus() throws {
        let list = try items(ObservationContract.payload(
            camera: .on, drained: [drained("imp-smile")], multiplePeopleFor: 3.04
        ))
        XCTAssertEqual(list.count, 1)
        XCTAssertEqual(list.first?["key"] as? String, "status.multiple_people")
        XCTAssertEqual((list.first?["for_s"] as? NSNumber)?.doubleValue, 3.0)
    }

    func testCurrentAbsenceSuppressesPersonItems() throws {
        let list = try items(ObservationContract.payload(camera: .on, drained: [
            drained("absent", ago: 0),
            drained("imp-smile", ago: 4),
            drained("tilt", ago: 3),
            drained("dark", ago: 0),
        ]))
        XCTAssertEqual(Set(list.compactMap { $0["key"] as? String }), ["presence.absent", "screen.dark"])
    }

    func testMutualExclusionAndOcclusion() throws {
        let list = try items(ObservationContract.payload(camera: .on, drained: [
            drained("mouth-wide"),
            drained("mouth-slight"),
            drained("eyes-closed"),
            drained("eyes-narrow"),
            drained("head-down", ago: 5),
            drained("head-up", ago: 1),
            drained("mouth-covered"),
            drained("imp-smile"),
            drained("two-heart"),
            drained("hands-touch"),
        ]))
        let keys = Set(list.compactMap { $0["key"] as? String })
        XCTAssertEqual(keys, ["eyes.closed", "head.up", "face.mouth_covered", "hands.heart"])
    }

    func testAtMostTwelveItemsKeptByGroupPriority() throws {
        let internalKeys = ["dark", "imp-smile", "imp-frown", "tilt", "turn-much", "head-down", "eye-one", "blink", "gaze",
                            "brow-up", "lean", "scene-eating", "scene-book", "far", "edge", "phone-flat", "phone-shake"]
        let list = try items(ObservationContract.payload(camera: .on, drained: internalKeys.map { drained($0) }))
        XCTAssertEqual(list.count, ObservationContract.maxItems)
        let keys = list.compactMap { $0["key"] as? String }
        XCTAssertEqual(keys.first, "screen.dark", "status·화면이 맨 앞")
        XCTAssertFalse(keys.contains("device.phone_flat"), "폰 상태는 가장 뒤라 먼저 빠진다")
        // 같은 묶음 안에서는 normal 이 low 보다 먼저.
        let face = keys.filter { $0.hasPrefix("face.") }
        XCTAssertEqual(face.first, "face.smile")
    }

    func testPayloadStaysWithinByteLimit() throws {
        var detail = TrackerDetail()
        detail.weak = true
        detail.count = 5
        let all = ObservationContract.internalToPublic.keys.sorted().map {
            drained($0, ago: 19.99, duration: 599.99, detail: detail, repeated: true)
        }
        let payload = try XCTUnwrap(ObservationContract.payload(camera: .on, drained: all))
        XCTAssertLessThanOrEqual(payload.json.count, ObservationContract.maxPayloadBytes)
        XCTAssertLessThanOrEqual(try items(payload).count, ObservationContract.maxItems)
    }
}

final class ObservationTurnRequestTests: XCTestCase {
    private func samplePayload() throws -> ObservationPayload {
        try XCTUnwrap(ObservationPayload(object: [
            "v": 1, "camera": "on", "items": [["key": "face.smile", "ago_s": 0.0]],
        ]))
    }

    func testMessageTurnBodyCarriesObservation() throws {
        let request = ConversationTurnRequest(
            characterRef: "lee", message: "hi", clientMessageID: "id-1", ttsClientID: nil,
            observation: try samplePayload()
        )
        let body = LiveConversationStreamTransport.body(for: request)
        let observation = try XCTUnwrap(body["observation"] as? [String: Any])
        XCTAssertEqual(observation["camera"] as? String, "on")
        XCTAssertEqual((observation["items"] as? [[String: Any]])?.first?["key"] as? String, "face.smile")
        XCTAssertEqual(body["message"] as? String, "hi")
        XCTAssertNotNil(try? JSONSerialization.data(withJSONObject: body))
    }

    func testMessageTurnWithoutObservationKeepsTodaysBody() {
        let request = ConversationTurnRequest(characterRef: "lee", message: "hi", clientMessageID: "id-1", ttsClientID: "tts")
        let body = LiveConversationStreamTransport.body(for: request)
        XCTAssertEqual(Set(body.keys), ["message", "client_message_id", "tts_client_id"])
    }

    /// 오프닝 스키마는 추가 필드를 거부한다. 관찰을 넘겨도 몸통에 실리면 안 된다.
    func testOpeningNeverCarriesObservation() throws {
        let opening = ConversationTurnRequest(
            kind: .opening, characterRef: "lee", message: nil, clientMessageID: nil, ttsClientID: "tts",
            observation: try samplePayload()
        )
        XCTAssertNil(opening.observation)
        let body = LiveConversationStreamTransport.body(for: opening)
        XCTAssertNil(body["observation"])
        XCTAssertEqual(Set(body.keys), ["tts_client_id"])

        let builtIn = LiveConversationStreamTransport.body(for: .opening(characterRef: "lee", ttsClientID: nil))
        XCTAssertTrue(builtIn.isEmpty)
    }
}

/// 번들에 모델이 들어 있고 엔진이 뜨는지. 사진은 쓰지 않는다(빈 화면 한 장).
final class ObservationEngineBundleTests: XCTestCase {
    func testBundledModelsLoadAndBlankFrameHasNoPerson() throws {
        let files = ObservationModelFiles.bundled(Bundle(for: CallCameraObserver.self))
        XCTAssertNotNil(files.faceSigLIP)
        XCTAssertNotNil(files.faceFinal)
        XCTAssertNotNil(files.hand)
        XCTAssertNotNil(files.handPair)
        XCTAssertNotNil(files.tongue)
        XCTAssertNotNil(files.scene)
        XCTAssertNotNil(files.siglip)
        let engine = try XCTUnwrap(Engine(files: files))
        XCTAssertNotNil(engine.siglip, "SigLIP2 가 번들에서 읽혀야 한다")
        let blank = CIImage(color: CIColor(red: 0.5, green: 0.5, blue: 0.5)).cropped(to: CGRect(x: 0, y: 0, width: 480, height: 640))
        let reading = engine.analyze(blank)
        XCTAssertFalse(reading.face)
        XCTAssertEqual(reading.faceCount, 0)
        XCTAssertTrue(reading.hands.isEmpty)
    }
}

import Foundation

/// 사용자 턴 요청에 `observation` 키로 실리는 값(관찰 계약 v1 의 wire 형식).
///
/// 이미 직렬화한 JSON 객체만 들고 다닌다. 전송 계층은 내용을 모르고 그대로 싣는다 —
/// 계약이 바뀌어도 이 타입과 전송 코드는 그대로 두고 `ObservationContract` 만 고친다.
nonisolated struct ObservationPayload: Equatable, Sendable {
    /// JSON 객체(사전) 한 덩이. 정렬된 키로 직렬화해 같은 내용이면 같은 값이 된다.
    let json: Data

    /// 사전이 아니거나 JSON 으로 바꿀 수 없으면 nil.
    init?(object: [String: Any]) {
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) else {
            return nil
        }
        json = data
    }

    /// 요청 몸통에 넣을 값.
    var jsonObject: Any? {
        try? JSONSerialization.jsonObject(with: json)
    }
}

/// 카메라 상태(계약의 `camera`).
nonisolated enum ObservationCameraState: String, Sendable {
    case on
    case off
    case denied
}

/// 엔진 내부 열쇠 → 공개 열쇠, 그리고 한 턴의 wire 를 만든다.
///
/// 정본: `ondevice-observation-handoff/docs/ondevice-observation/observation-contract-v1.json`
/// (사람용: `2026-10-09-observation-contract-v1.md`). 표를 바꾸면 그쪽부터 고친다.
///
/// ```json
/// {"v":1,"camera":"on","items":[{"key":"face.smile","ago_s":0.0,"for_s":2.4}, …]}
/// ```
///
/// 이 앱에서 내지 않는 것: `sound.*`(통화 중 마이크는 WebRTC 가 쥐고 있어 소리 분류를 돌리지 않는다),
/// late-night, 아기 소리, 손가락 비트, 확장 손짓 후보, 좌표·확률 같은 숫자.
nonisolated enum ObservationContract {
    static let version = 1
    static let maxItems = 12
    static let maxPayloadBytes = 2048
    static let maxAgo: TimeInterval = 20
    static let maxFor: TimeInterval = 600
    static let maxSingleHandItems = 2
    static let maxTwoHandItems = 1

    enum Kind: Sendable { case event, state, status }

    /// 공개 항목 하나(직렬화 전).
    struct PublicItem: Equatable, Sendable {
        var key: String
        var ago: TimeInterval
        var forSeconds: TimeInterval?
        var side: String?
        var place: String?
        var weak = false
        var count: Int?
        var gap: Int?
        var repeated = false

        var group: String { String(key.split(separator: ".").first ?? "") }
    }

    // MARK: - 한 턴의 payload

    /// 카메라가 켜져 있지 않으면 nil — 요청에 `observation` 을 싣지 않는다(지금 서버와 같은 몸통).
    /// 여러 사람이 보이는 중이면 `[status.multiple_people]` 하나만 싣는다.
    static func payload(
        camera: ObservationCameraState,
        drained: [DrainedObservation],
        multiplePeopleFor: TimeInterval? = nil
    ) -> ObservationPayload? {
        guard camera == .on else { return nil }
        let items: [PublicItem]
        if let multiplePeopleFor {
            items = [PublicItem(key: "status.multiple_people", ago: 0, forSeconds: max(0, multiplePeopleFor))]
        } else {
            items = select(drained.compactMap(publicItem(for:)))
        }
        return encode(camera: camera, items: items)
    }

    /// 계약의 wire 객체로 직렬화한다. 2048바이트를 넘으면 우선순위가 낮은 것부터 뺀다.
    static func encode(camera: ObservationCameraState, items: [PublicItem]) -> ObservationPayload? {
        var kept = camera == .on ? items : []
        while true {
            let object: [String: Any] = [
                "v": version,
                "camera": camera.rawValue,
                "items": kept.map(wireObject(_:)),
            ]
            guard let payload = ObservationPayload(object: object) else { return nil }
            if payload.json.count <= maxPayloadBytes || kept.isEmpty { return payload }
            kept.removeLast()
        }
    }

    private static func wireObject(_ item: PublicItem) -> [String: Any] {
        var out: [String: Any] = ["key": item.key, "ago_s": oneDecimal(min(max(item.ago, 0), maxAgo))]
        if let forSeconds = item.forSeconds { out["for_s"] = oneDecimal(min(max(forSeconds, 0), maxFor)) }
        if let side = item.side { out["side"] = side }
        if let place = item.place { out["where"] = place }
        if item.weak { out["weak"] = true }
        if let count = item.count { out["count_5m"] = min(max(count, 2), 20) }
        if let gap = item.gap { out["gap_s"] = min(max(gap, 5), 3600) }
        if item.repeated { out["repeat"] = true }
        return out
    }

    /// 소수 한 자리. Double 을 그대로 넣으면 0.30000000000000004 처럼 나갈 수 있다.
    private static func oneDecimal(_ value: Double) -> NSDecimalNumber {
        NSDecimalNumber(string: String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), value))
    }

    // MARK: - 내부 → 공개

    /// 내부 항목 하나 → 공개 항목. 계약에 없는 것(모르는 열쇠, 보내지 않기로 한 것)은 nil.
    static func publicItem(for drained: DrainedObservation) -> PublicItem? {
        let item = drained.item
        let key: String
        var side: String?
        var place: String?
        if let hand = item.detail.hand {
            // 손은 가변 열쇠 문자열을 파싱하지 않고 엔진의 Hand·HandRules.place 구조에서 만든다.
            if item.kind == .event {
                key = "hand.wave"
            } else if let shape = hand.shape {
                guard let mapped = handShapes[shape] else { return nil }
                key = mapped
            } else {
                key = "hand.visible"
            }
            side = sides[hand.side]
            place = places[hand.place]
        } else {
            guard let mapped = internalToPublic[item.internalKey] else { return nil }
            key = mapped
        }
        let kind = kind(of: key)
        return PublicItem(
            key: key,
            ago: drained.ago,
            forSeconds: kind == .event ? nil : item.duration,
            side: side,
            place: place,
            weak: item.detail.weak,
            count: countable.contains(key) ? item.detail.count.flatMap { $0 >= 2 ? $0 : nil } : nil,
            gap: key == "presence.returned" ? item.detail.gapSeconds : nil,
            repeated: kind == .event ? false : drained.repeated
        )
    }

    // MARK: - 고르기(중복·배타·한도·우선순위)

    static func select(_ input: [PublicItem]) -> [PublicItem] {
        // (key, side) 하나에 하나. 가장 최근 것을 남기고, 횟수는 큰 것을 가져간다.
        var byIdentity: [String: PublicItem] = [:]
        for item in input {
            let id = item.key + "|" + (item.side ?? "")
            if var old = byIdentity[id] {
                let count = [old.count, item.count].compactMap { $0 }.max()
                if item.ago < old.ago { old = item }
                old.count = count
                byIdentity[id] = old
            } else {
                byIdentity[id] = item
            }
        }
        var items = Array(byIdentity.values)
        let keys = Set(items.map(\.key))

        // 사람이 지금 안 보이면 사람에 대한 항목은 싣지 않는다. 끝난 '안 보임'은 돌아옴 사건이 대신 말한다.
        if let absent = items.first(where: { $0.key == "presence.absent" }) {
            if absent.ago <= ObservationBuffer.stillOnTolerance {
                items.removeAll { personGroups.contains($0.group) }
            } else {
                items.removeAll { $0.key == "presence.absent" }
            }
        }
        // 가림: 사실(가림)만 남기고 가려진 부위의 판단은 뺀다(Engine.faceWords 와 같은 규칙).
        if keys.contains("face.mouth_covered") {
            items.removeAll { ($0.key.hasPrefix("face.mouth_") && $0.key != "face.mouth_covered")
                || ["face.lips_pursed", "face.tongue_out", "face.smile"].contains($0.key) }
        }
        if keys.contains("face.eyes_covered") {
            items.removeAll { $0.group == "eyes" || $0.group == "brows" || $0.key == "face.frown" }
        }
        // 앞의 것이 있으면 뒤의 것은 뺀다.
        for chain in exclusiveChains {
            guard let winner = chain.first(where: { key in items.contains { $0.key == key } }) else { continue }
            let losers = Set(chain.drop(while: { $0 != winner }).dropFirst())
            items.removeAll { losers.contains($0.key) }
        }
        // 둘 중 하나만: 더 최근 것.
        for pair in exclusivePairs {
            let present = items.filter { pair.contains($0.key) }
            guard present.count > 1, let latest = present.min(by: { $0.ago < $1.ago }) else { continue }
            items.removeAll { pair.contains($0.key) && $0.key != latest.key }
        }
        if items.contains(where: { twoHandGestures.contains($0.key) }) {
            items.removeAll { $0.key == "hands.touching" }
        }
        if keys.contains("scene.cat") || keys.contains("scene.dog") {
            items.removeAll { $0.key == "scene.pet" }
        }
        // 같은 손에 모양이 있으면 '손이 보임'은 뺀다 — 같은 손을 두 번 말하는 것이고, 한 손 한도(2)를 먹어
        // 모양을 밀어낸다. (브이를 한 뒤 손을 내리면 '손이 보임'이 더 최근이라 정렬에서 앞서고,
        // 다른 손이나 좌우가 뒤바뀐 읽기가 하나 더 있으면 브이가 빠졌다 — 2026-10-09 TestFlight)
        let shapedSides = Set(items.filter(isHandShape).map { $0.side ?? "" })
        items.removeAll { $0.key == "hand.visible" && shapedSides.contains($0.side ?? "") }

        items.sort(by: isHigherPriority)
        // 손 한도: 한 손 모양 2개, 두 손 손짓 1개(흔들기 사건은 손 모양과 따로 센다).
        var single = 0, waves = 0, pairs = 0
        items = items.filter { item in
            if item.key == "hand.wave" { waves += 1; return waves <= maxSingleHandItems }
            if item.group == "hand" { single += 1; return single <= maxSingleHandItems }
            if item.group == "hands" { pairs += 1; return pairs <= maxTwoHandItems }
            return true
        }
        return Array(items.prefix(maxItems))
    }

    private static func isHigherPriority(_ a: PublicItem, _ b: PublicItem) -> Bool {
        let ga = groupPriority.firstIndex(of: a.group) ?? groupPriority.count
        let gb = groupPriority.firstIndex(of: b.group) ?? groupPriority.count
        if ga != gb { return ga < gb }
        // 한 손 묶음 안에서는 모양이 '손이 보임'보다 먼저다(약하게 본 모양이라도). 한도에서 모양이 남는다.
        let sa = isHandShape(a), sb = isHandShape(b)
        if sa != sb { return sa }
        let na = !isLowConfidence(a.key) && !a.weak
        let nb = !isLowConfidence(b.key) && !b.weak
        if na != nb { return na }
        if a.ago != b.ago { return a.ago < b.ago }
        if (a.forSeconds ?? 0) != (b.forSeconds ?? 0) { return (a.forSeconds ?? 0) > (b.forSeconds ?? 0) }
        if a.key != b.key { return a.key < b.key }
        return (a.side ?? "") < (b.side ?? "")
    }

    /// 한 손 모양 항목인가(`hand.visible`·`hand.wave` 가 아닌 `hand.*`).
    static func isHandShape(_ item: PublicItem) -> Bool {
        item.group == "hand" && item.key != "hand.visible" && item.key != "hand.wave"
    }

    /// 계약에서 confidence 가 low 인 열쇠(소리는 전부 low).
    static func isLowConfidence(_ key: String) -> Bool {
        lowConfidence.contains(key) || key.hasPrefix("sound.")
    }

    static func kind(of key: String) -> Kind {
        if statusKeys.contains(key) { return .status }
        if eventKeys.contains(key) || key.hasPrefix("sound.") { return .event }
        return .state
    }

    // MARK: - 표 (observation-contract-v1.json 에서 옮김)

    static let groupPriority = ["status", "presence", "screen", "hands", "hand", "head", "eyes", "face",
                                "brows", "body", "scene", "sound", "position", "device"]
    /// `presence.absent` 가 켜져 있으면 빼는 묶음.
    static let personGroups: Set<String> = ["face", "eyes", "brows", "head", "hand", "hands", "body", "position"]

    static let statusKeys: Set<String> = ["status.multiple_people", "presence.absent", "screen.dark", "screen.bright"]
    static let eventKeys: Set<String> = ["presence.returned", "face.eyes_uncovered", "eyes.wink", "head.nod", "head.shake", "hand.wave"]
    static let countable: Set<String> = ["presence.returned", "face.mouth_open", "face.tongue_out", "eyes.closed", "eyes.wink",
                                         "hand.wave", "body.arms_up", "sound.laugh", "sound.cough", "sound.sneeze", "sound.sigh"]
    static let lowConfidence: Set<String> = [
        "face.frown", "face.mouth_slightly_open", "face.mouth_corners_up", "face.mouth_corners_down", "face.mouth_stretched",
        "face.lips_pursed", "face.eyes_uncovered", "eyes.one_closed", "eyes.wink", "eyes.narrowed", "eyes.blinking_often",
        "eyes.looking_aside", "brows.lowered", "brows.raised", "head.nod", "head.shake", "hand.finger_heart", "hand.wave",
        "hands.touching", "body.arms_up", "body.leaning", "body.lying", "scene.outdoors", "scene.book", "scene.makeup",
        "scene.phone_at_ear", "scene.pet", "device.phone_shaking",
    ]

    static let exclusiveChains: [[String]] = [
        ["face.mouth_open", "face.mouth_slightly_open"],
        ["eyes.closed", "eyes.one_closed", "eyes.narrowed"],
        ["head.turned_away", "head.turned_slightly"],
        ["position.cut_off", "position.at_edge"],
        ["scene.eating", "scene.food_visible"],
        ["scene.drinking", "scene.drink_visible"],
        ["scene.holding_instrument", "scene.instrument_visible"],
        ["scene.holding_game_device", "scene.game_device_visible"],
    ]
    static let exclusivePairs: [Set<String>] = [
        ["head.down", "head.up"],
        ["position.very_close", "position.far"],
    ]
    static let twoHandGestures: Set<String> = ["hands.heart", "hands.palms_together", "hands.t_sign", "hands.x_sign", "hands.frame"]

    /// 손 모양(엔진 분류 이름) → 공개 열쇠.
    static let handShapes: [String: String] = [
        "thumbs_up": "hand.thumbs_up", "thumbs_down": "hand.thumbs_down", "v_sign": "hand.v_sign",
        "hand_raised": "hand.open_palm", "fist": "hand.fist", "point": "hand.point",
        "middle_finger": "hand.middle_finger", "ok": "hand.ok", "pinky": "hand.pinky", "call": "hand.call",
        "rock": "hand.rock", "gun": "hand.finger_gun", "l_sign": "hand.l_sign", "heart": "hand.finger_heart",
    ]
    /// `Hand.side`(사람 기준) → 공개 값. 모르면 nil.
    static let sides: [String: String] = ["왼손": "left", "오른손": "right"]
    /// `HandRules.place` 이름 → 공개 `where`.
    static let places: [String: String] = [
        "눈": "on_eyes", "코·입": "on_mouth", "이마": "on_forehead", "턱": "on_chin", "볼": "on_cheek",
        "머리 위": "above_head", "귀 옆": "beside_ear", "턱 아래": "below_chin", "얼굴 옆": "beside_face",
        "몸 앞": "in_front_of_body", "얼굴 없이 손만": "hand_only",
    ]

    /// 손을 뺀 내부 열쇠 → 공개 열쇠. 여기 없는 열쇠는 보내지 않는다(late-night, 아기 소리, 그 밖의 동물 …).
    static let internalToPublic: [String: String] = [
        "people": "status.multiple_people",
        "absent": "presence.absent", "returned": "presence.returned",
        "dark": "screen.dark", "bright": "screen.bright",
        "imp-smile": "face.smile", "imp-frown": "face.frown",
        "mouth-wide": "face.mouth_open", "mouth-slight": "face.mouth_slightly_open",
        "corner-up": "face.mouth_corners_up", "corner-down": "face.mouth_corners_down",
        "mouth-stretch": "face.mouth_stretched", "pout": "face.lips_pursed", "tongue": "face.tongue_out",
        "mouth-covered": "face.mouth_covered", "eyes-covered": "face.eyes_covered", "peekaboo": "face.eyes_uncovered",
        "eyes-closed": "eyes.closed", "eye-one": "eyes.one_closed", "wink": "eyes.wink", "eyes-narrow": "eyes.narrowed",
        "blink": "eyes.blinking_often", "gaze": "eyes.looking_aside",
        "brow-down": "brows.lowered", "brow-up": "brows.raised",
        "turn-much": "head.turned_away", "turn-slight": "head.turned_slightly", "head-down": "head.down",
        "head-up": "head.up", "tilt": "head.tilted", "nod": "head.nod", "shake": "head.shake",
        "very-close": "position.very_close", "far": "position.far", "cut": "position.cut_off", "edge": "position.at_edge",
        "two-heart": "hands.heart", "two-holy": "hands.palms_together", "two-timeout": "hands.t_sign",
        "two-xsign": "hands.x_sign", "two-frame": "hands.frame", "hands-touch": "hands.touching",
        "arms-up": "body.arms_up", "lean": "body.leaning", "lying": "body.lying",
        "scene-eating": "scene.eating", "scene-drinking": "scene.drinking", "scene-food": "scene.food_visible",
        "scene-drink": "scene.drink_visible", "scene-brushing": "scene.brushing_teeth",
        "scene-vehicle": "scene.in_vehicle", "scene-car": "scene.in_vehicle", "scene-headphones": "scene.headphones",
        "scene-instrument2": "scene.holding_instrument", "scene-instrument": "scene.instrument_visible",
        "scene-cooking": "scene.cooking", "scene-smoking": "scene.smoking", "scene-game2": "scene.holding_game_device",
        "scene-game": "scene.game_device_visible", "scene-outdoors": "scene.outdoors", "scene-outdoor": "scene.outdoors",
        "scene-book": "scene.book", "scene-makeup": "scene.makeup", "scene-phone2": "scene.phone_at_ear",
        "animal-cat": "scene.cat", "animal-dog": "scene.dog", "animal-pet": "scene.pet",
        // 소리: 표는 계약대로 두지만 이 앱은 지금 소리를 분류하지 않아 실제로는 나오지 않는다.
        "snd-laugh": "sound.laugh", "snd-cough": "sound.cough", "snd-sneeze": "sound.sneeze", "snd-clap": "sound.clap",
        "snd-snap": "sound.finger_snap", "snd-sigh": "sound.sigh", "snd-hiccup": "sound.hiccup", "snd-snore": "sound.snore",
        "snd-nose": "sound.nose_blow", "snd-sing": "sound.singing", "snd-whistle": "sound.whistle",
        "snd-whisper": "sound.whisper", "snd-shout": "sound.shout", "snd-cry": "sound.crying", "snd-music": "sound.music",
        "snd-dog": "sound.dog_bark", "snd-cat": "sound.cat_meow", "snd-doorbell": "sound.doorbell",
        "snd-knock": "sound.knock", "snd-ring": "sound.phone_ring", "snd-alarm": "sound.alarm",
        "snd-typing": "sound.typing", "snd-eat": "sound.eating", "snd-brush": "sound.toothbrush",
        "snd-dryer": "sound.hair_dryer", "snd-vacuum": "sound.vacuum", "snd-thunder": "sound.thunder",
        "snd-rain": "sound.rain", "snd-siren": "sound.siren",
        "phone-flat": "device.phone_flat", "phone-shake": "device.phone_shaking",
    ]
}

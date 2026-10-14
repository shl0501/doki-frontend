package com.dokilabs.android.observation

import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.roundToLong

/**
 * 추적기 내부 열쇠 → 공개 열쇠, 그리고 한 턴의 wire(관찰 계약 v1). iOS `ObservationContract` 이식 —
 * 표와 고르기 규칙이 같다. 정본: ondevice-observation-handoff/docs/ondevice-observation/observation-contract-v1.json.
 *
 * ```json
 * {"v":1,"camera":"on","items":[{"key":"hand.v_sign","ago_s":0.4,"for_s":2.4,"side":"right","where":"beside_face"}]}
 * ```
 * 소리(`sound.*`)는 내지 않는다 — 통화 중 마이크는 통화 회선이 쥐고 있다(iOS 와 같다).
 */
object ObservationContract {
    const val VERSION = 1
    const val MAX_ITEMS = 12
    const val MAX_PAYLOAD_BYTES = 2048
    const val MAX_AGO = 20.0
    const val MAX_FOR = 600.0
    const val MAX_SINGLE_HAND_ITEMS = 2
    const val MAX_TWO_HAND_ITEMS = 1
    private const val STILL_ON_TOLERANCE = 1.0

    enum class Kind { EVENT, STATE, STATUS }

    data class PublicItem(
        val key: String,
        val ago: Double,
        val forSeconds: Double? = null,
        val side: String? = null,
        val place: String? = null,
        val weak: Boolean = false,
        val count: Int? = null,
        val gap: Int? = null,
        val repeated: Boolean = false,
    ) {
        val group: String get() = key.substringBefore('.')
    }

    /** 카메라가 켜져 있지 않으면 null. 여러 사람이 보이는 중이면 `status.multiple_people` 하나만. */
    fun payload(cameraOn: Boolean, drained: List<ObservationBuffer.Drained>, multiplePeopleFor: Double? = null): String? {
        if (!cameraOn) return null
        val items = if (multiplePeopleFor != null) {
            listOf(PublicItem("status.multiple_people", ago = 0.0, forSeconds = maxOf(0.0, multiplePeopleFor)))
        } else {
            select(drained.mapNotNull(::publicItem))
        }
        return encode(items)
    }

    fun encode(items: List<PublicItem>): String {
        var kept = items
        while (true) {
            val json = JSONObject()
                .put("v", VERSION)
                .put("camera", "on")
                .put("items", JSONArray(kept.map(::wire)))
                .toString()
            if (json.toByteArray(Charsets.UTF_8).size <= MAX_PAYLOAD_BYTES || kept.isEmpty()) return json
            kept = kept.dropLast(1)
        }
    }

    private fun wire(item: PublicItem): JSONObject {
        val out = JSONObject().put("key", item.key).put("ago_s", oneDecimal(item.ago.coerceIn(0.0, MAX_AGO)))
        item.forSeconds?.let { out.put("for_s", oneDecimal(it.coerceIn(0.0, MAX_FOR))) }
        item.side?.let { out.put("side", it) }
        item.place?.let { out.put("where", it) }
        if (item.weak) out.put("weak", true)
        item.count?.let { out.put("count_5m", it.coerceIn(2, 20)) }
        item.gap?.let { out.put("gap_s", it.coerceIn(5, 3600)) }
        if (item.repeated) out.put("repeat", true)
        return out
    }

    private fun oneDecimal(value: Double): Double = (value * 10).roundToLong() / 10.0

    /** 내부 항목 → 공개 항목. 계약에 없는 것은 null. */
    fun publicItem(drained: ObservationBuffer.Drained): PublicItem? {
        val item = drained.item
        val hand = item.detail.hand
        val key: String
        var side: String? = null
        var place: String? = null
        if (hand != null) {
            key = when {
                item.event -> "hand.wave"
                hand.shape != null -> HAND_SHAPES[hand.shape] ?: return null
                else -> "hand.visible"
            }
            side = SIDES[hand.side]
            place = PLACES[hand.place]
        } else {
            key = INTERNAL_TO_PUBLIC[item.internalKey] ?: return null
        }
        val kind = kind(key)
        return PublicItem(
            key = key,
            ago = drained.agoSeconds,
            forSeconds = if (kind == Kind.EVENT) null else item.duration,
            side = side,
            place = place,
            weak = item.detail.weak,
            count = if (key in COUNTABLE) item.detail.count?.takeIf { it >= 2 } else null,
            gap = if (key == "presence.returned") item.detail.gapSeconds else null,
            repeated = if (kind == Kind.EVENT) false else drained.repeated,
        )
    }

    fun select(input: List<PublicItem>): List<PublicItem> {
        // (key, side) 하나에 하나. 가장 최근 것, 횟수는 큰 것.
        val byIdentity = LinkedHashMap<String, PublicItem>()
        for (item in input) {
            val id = item.key + "|" + (item.side ?: "")
            val old = byIdentity[id]
            if (old == null) {
                byIdentity[id] = item
            } else {
                val count = listOfNotNull(old.count, item.count).maxOrNull()
                byIdentity[id] = (if (item.ago < old.ago) item else old).copy(count = count)
            }
        }
        var items = byIdentity.values.toMutableList()
        val keys = items.map { it.key }.toSet()
        // 사람이 지금 안 보이면 사람에 대한 항목은 싣지 않는다. 끝난 '안 보임'은 돌아옴 사건이 대신 말한다.
        items.firstOrNull { it.key == "presence.absent" }?.let { absent ->
            if (absent.ago <= STILL_ON_TOLERANCE) items.removeAll { it.group in PERSON_GROUPS }
            else items.removeAll { it.key == "presence.absent" }
        }
        // 가림: 가림만 남기고 가려진 부위의 판단은 뺀다.
        if ("face.mouth_covered" in keys) {
            items.removeAll {
                (it.key.startsWith("face.mouth_") && it.key != "face.mouth_covered") ||
                    it.key in setOf("face.lips_pursed", "face.tongue_out", "face.smile")
            }
        }
        if ("face.eyes_covered" in keys) items.removeAll { it.group == "eyes" || it.group == "brows" || it.key == "face.frown" }
        for (chain in EXCLUSIVE_CHAINS) {
            val winner = chain.firstOrNull { k -> items.any { it.key == k } } ?: continue
            val losers = chain.dropWhile { it != winner }.drop(1).toSet()
            items.removeAll { it.key in losers }
        }
        for (pair in EXCLUSIVE_PAIRS) {
            val present = items.filter { it.key in pair }
            if (present.size < 2) continue
            val latest = present.minByOrNull { it.ago }!!
            items.removeAll { it.key in pair && it.key != latest.key }
        }
        if (items.any { it.key in TWO_HAND_GESTURES }) items.removeAll { it.key == "hands.touching" }
        if ("scene.cat" in keys || "scene.dog" in keys) items.removeAll { it.key == "scene.pet" }
        // 같은 손에 모양이 있으면 '손이 보임'은 뺀다.
        val shapedSides = items.filter(::isHandShape).map { it.side ?: "" }.toSet()
        items.removeAll { it.key == "hand.visible" && (it.side ?: "") in shapedSides }

        items.sortWith(::compare)
        var single = 0
        var waves = 0
        var pairs = 0
        items = items.filter { item ->
            when {
                item.key == "hand.wave" -> { waves += 1; waves <= MAX_SINGLE_HAND_ITEMS }
                item.group == "hand" -> { single += 1; single <= MAX_SINGLE_HAND_ITEMS }
                item.group == "hands" -> { pairs += 1; pairs <= MAX_TWO_HAND_ITEMS }
                else -> true
            }
        }.toMutableList()
        return items.take(MAX_ITEMS)
    }

    private fun compare(a: PublicItem, b: PublicItem): Int {
        val ga = GROUP_PRIORITY.indexOf(a.group).let { if (it < 0) GROUP_PRIORITY.size else it }
        val gb = GROUP_PRIORITY.indexOf(b.group).let { if (it < 0) GROUP_PRIORITY.size else it }
        if (ga != gb) return ga.compareTo(gb)
        val sa = isHandShape(a)
        val sb = isHandShape(b)
        if (sa != sb) return if (sa) -1 else 1
        val na = a.key !in LOW_CONFIDENCE && !a.weak
        val nb = b.key !in LOW_CONFIDENCE && !b.weak
        if (na != nb) return if (na) -1 else 1
        if (a.ago != b.ago) return a.ago.compareTo(b.ago)
        val fa = a.forSeconds ?: 0.0
        val fb = b.forSeconds ?: 0.0
        if (fa != fb) return fb.compareTo(fa)
        if (a.key != b.key) return a.key.compareTo(b.key)
        return (a.side ?: "").compareTo(b.side ?: "")
    }

    fun isHandShape(item: PublicItem) = item.group == "hand" && item.key != "hand.visible" && item.key != "hand.wave"

    fun kind(key: String): Kind = when (key) {
        in STATUS_KEYS -> Kind.STATUS
        in EVENT_KEYS -> Kind.EVENT
        else -> Kind.STATE
    }

    // ---- 표 (observation-contract-v1.json · iOS ObservationContract 에서 옮김)

    private val GROUP_PRIORITY = listOf(
        "status", "presence", "screen", "hands", "hand", "head", "eyes", "face",
        "brows", "body", "scene", "sound", "position", "device",
    )
    private val PERSON_GROUPS = setOf("face", "eyes", "brows", "head", "hand", "hands", "body", "position")
    private val STATUS_KEYS = setOf("status.multiple_people", "presence.absent", "screen.dark", "screen.bright")
    private val EVENT_KEYS = setOf("presence.returned", "face.eyes_uncovered", "eyes.wink", "head.nod", "head.shake", "hand.wave")
    private val COUNTABLE = setOf(
        "presence.returned", "face.mouth_open", "face.tongue_out", "eyes.closed", "eyes.wink", "hand.wave", "body.arms_up",
    )
    private val LOW_CONFIDENCE = setOf(
        "face.frown", "face.mouth_slightly_open", "face.mouth_corners_up", "face.mouth_corners_down", "face.mouth_stretched",
        "face.lips_pursed", "face.eyes_uncovered", "eyes.one_closed", "eyes.wink", "eyes.narrowed", "eyes.blinking_often",
        "eyes.looking_aside", "brows.lowered", "brows.raised", "head.nod", "head.shake", "hand.finger_heart", "hand.wave",
        "hands.touching", "body.arms_up", "body.leaning", "body.lying", "scene.outdoors", "scene.book", "scene.makeup",
        "scene.phone_at_ear", "scene.pet", "device.phone_shaking",
    )
    private val EXCLUSIVE_CHAINS = listOf(
        listOf("face.mouth_open", "face.mouth_slightly_open"),
        listOf("eyes.closed", "eyes.one_closed", "eyes.narrowed"),
        listOf("head.turned_away", "head.turned_slightly"),
        listOf("position.cut_off", "position.at_edge"),
        listOf("scene.eating", "scene.food_visible"),
        listOf("scene.drinking", "scene.drink_visible"),
        listOf("scene.holding_instrument", "scene.instrument_visible"),
        listOf("scene.holding_game_device", "scene.game_device_visible"),
    )
    private val EXCLUSIVE_PAIRS = listOf(setOf("head.down", "head.up"), setOf("position.very_close", "position.far"))
    private val TWO_HAND_GESTURES = setOf("hands.heart", "hands.palms_together", "hands.t_sign", "hands.x_sign", "hands.frame")

    val HAND_SHAPES = mapOf(
        "thumbs_up" to "hand.thumbs_up", "thumbs_down" to "hand.thumbs_down", "v_sign" to "hand.v_sign",
        "hand_raised" to "hand.open_palm", "fist" to "hand.fist", "point" to "hand.point",
        "middle_finger" to "hand.middle_finger", "ok" to "hand.ok", "pinky" to "hand.pinky", "call" to "hand.call",
        "rock" to "hand.rock", "gun" to "hand.finger_gun", "l_sign" to "hand.l_sign", "heart" to "hand.finger_heart",
    )
    private val SIDES = mapOf("왼손" to "left", "오른손" to "right")
    private val PLACES = mapOf(
        "눈" to "on_eyes", "코·입" to "on_mouth", "이마" to "on_forehead", "턱" to "on_chin", "볼" to "on_cheek",
        "머리 위" to "above_head", "귀 옆" to "beside_ear", "턱 아래" to "below_chin", "얼굴 옆" to "beside_face",
        "몸 앞" to "in_front_of_body", "얼굴 없이 손만" to "hand_only",
    )
    private val INTERNAL_TO_PUBLIC = mapOf(
        "people" to "status.multiple_people",
        "absent" to "presence.absent", "returned" to "presence.returned",
        "dark" to "screen.dark", "bright" to "screen.bright",
        "imp-smile" to "face.smile", "imp-frown" to "face.frown",
        "mouth-wide" to "face.mouth_open", "mouth-slight" to "face.mouth_slightly_open",
        "corner-up" to "face.mouth_corners_up", "corner-down" to "face.mouth_corners_down",
        "mouth-stretch" to "face.mouth_stretched", "pout" to "face.lips_pursed", "tongue" to "face.tongue_out",
        "mouth-covered" to "face.mouth_covered", "eyes-covered" to "face.eyes_covered", "peekaboo" to "face.eyes_uncovered",
        "eyes-closed" to "eyes.closed", "eye-one" to "eyes.one_closed", "wink" to "eyes.wink", "eyes-narrow" to "eyes.narrowed",
        "blink" to "eyes.blinking_often", "gaze" to "eyes.looking_aside",
        "brow-down" to "brows.lowered", "brow-up" to "brows.raised",
        "turn-much" to "head.turned_away", "turn-slight" to "head.turned_slightly", "head-down" to "head.down",
        "head-up" to "head.up", "tilt" to "head.tilted", "nod" to "head.nod", "shake" to "head.shake",
        "very-close" to "position.very_close", "far" to "position.far", "cut" to "position.cut_off", "edge" to "position.at_edge",
        "two-heart" to "hands.heart", "two-holy" to "hands.palms_together", "two-timeout" to "hands.t_sign",
        "two-xsign" to "hands.x_sign", "two-frame" to "hands.frame", "hands-touch" to "hands.touching",
        "arms-up" to "body.arms_up", "lean" to "body.leaning", "lying" to "body.lying",
        "scene-eating" to "scene.eating", "scene-drinking" to "scene.drinking", "scene-food" to "scene.food_visible",
        "scene-drink" to "scene.drink_visible", "scene-brushing" to "scene.brushing_teeth",
        "scene-vehicle" to "scene.in_vehicle", "scene-car" to "scene.in_vehicle", "scene-headphones" to "scene.headphones",
        "scene-instrument2" to "scene.holding_instrument", "scene-instrument" to "scene.instrument_visible",
        "scene-cooking" to "scene.cooking", "scene-smoking" to "scene.smoking", "scene-game2" to "scene.holding_game_device",
        "scene-game" to "scene.game_device_visible", "scene-outdoors" to "scene.outdoors", "scene-outdoor" to "scene.outdoors",
        "scene-book" to "scene.book", "scene-makeup" to "scene.makeup", "scene-phone2" to "scene.phone_at_ear",
        "animal-cat" to "scene.cat", "animal-dog" to "scene.dog", "animal-pet" to "scene.pet",
        "phone-flat" to "device.phone_flat", "phone-shake" to "device.phone_shaking",
    )
}

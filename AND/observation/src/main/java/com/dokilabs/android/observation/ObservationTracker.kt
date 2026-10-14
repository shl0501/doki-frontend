package com.dokilabs.android.observation

import kotlin.math.abs
import kotlin.math.hypot

/*
 * iOS ObservationTracker 이식(ondevice-observation-handoff/tools/vision-poc/Observation.swift, 2026-10-09).
 * **해석하지 않고, 보이는 것을 항목별로.** 기준값·문턱은 iOS 와 같다. 바꿀 때는 두 플랫폼을 함께 고친다.
 * iOS 는 열쇠마다 LLM 용 한국어 문장도 만들지만, 앱이 서버로 보내는 것은 열쇠뿐이라 문장은 옮기지 않았다.
 */

class FaceState(
    val measure: FaceMeasure,
    /** 표정 분류기 확률(부드럽게 섞은 것). */
    val probs: Map<String, Double>,
    /** 문턱을 넘은 표정 낱말(손에 가려 믿을 수 없는 것은 뺌). */
    val on: Set<String>,
    val yaw: Double,
    val pitch: Double,
    val roll: Double,
    val eyesCovered: Boolean,
    val mouthCovered: Boolean,
)

class BodyState(val armsUp: Boolean, val shoulderTilt: Double)

class FrameState(
    val time: Double,
    val face: FaceState?,
    val faceCount: Int,
    val hands: List<Hand>,
    /** 최근 5장 중 3장 이상 본 손 모양. */
    val stableShapes: Set<String>,
    val brightness: Double,
    val width: Int,
    val height: Int,
    /** 사용자가 말하는 중 — 입 모양 항목을 내지 않는다. */
    val speaking: Boolean = false,
    val body: BodyState? = null,
    /** 폰 상태 열쇠(`phone-flat` · `phone-shake`). */
    val device: List<String> = emptyList(),
    val animals: List<String> = emptyList(),
    val scene: List<String> = emptyList(),
    val tongue: Double? = null,
    val tongueThreshold: Double = 0.5,
)

data class HandDetail(val shape: String?, val side: String, val place: String, val waving: Boolean)

/** 열쇠 문자열에 담기지 않는 구조 정보(iOS `TrackerDetail`). */
data class TrackerDetail(
    var weak: Boolean = false,
    var count: Int? = null,
    var gapSeconds: Int? = null,
    var hand: HandDetail? = null,
)

/** 그 사람의 평소 얼굴. 최근 2분의 중앙값(iOS `PersonalBaseline`). */
class PersonalBaseline {
    private val samples = ArrayList<Pair<Double, Map<String, Double>>>()
    private var lastSampleAt = -1.0
    private var lastComputedAt = -100.0
    var values: Map<String, Double>? = null
        private set

    fun add(r: Map<String, Double>, t: Double) {
        if (t - lastSampleAt < 0.5) return
        lastSampleAt = t
        samples.add(Pair(t, r))
        samples.removeAll { t - it.first > WINDOW }
        val first = samples.firstOrNull() ?: return
        if (t - first.first < SECONDS - 0.5 || samples.size < 8 || t - lastComputedAt < 5) return
        lastComputedAt = t
        val out = HashMap<String, Double>()
        for (k in r.keys) {
            val v = samples.mapNotNull { it.second[k] }.sorted()
            if (v.isNotEmpty()) out[k] = v[v.size / 2]
        }
        values = out
    }

    companion object {
        const val SECONDS = 5.0
        const val WINDOW = 120.0
    }
}

class ObservationTracker {
    /** 지금 유지 조건을 넘긴 항목(무리, 열쇠). 무리 "방금" 은 사건이다. */
    data class Observed(val group: String, val key: String)

    /** 마지막 [observe] 의 열쇠별 구조 정보. */
    var details: Map<String, TrackerDetail> = emptyMap()
        private set
    private val detailMap = HashMap<String, TrackerDetail>()
    private val eventGaps = HashMap<String, Int>()
    private val history = ArrayList<FrameState>()
    private val baseline = PersonalBaseline()
    private val since = HashMap<String, Double>()
    private val lastSeen = HashMap<String, Double>()
    private val events = ArrayList<Pair<String, Double>>()
    private var absentSince: Double? = null
    private var eyesCoveredSince: Double? = null
    private val occurrences = HashMap<String, MutableList<Double>>()
    private var keptBefore = emptySet<String>()
    private val blinkTimes = ArrayList<Double>()
    private var eyesWereOpen = true
    private var oneEyeSince: Double? = null
    private var oneEyeFrames = 0
    private var oneEyeLast = 0.0
    private var lastHeadMotionAt = -100.0

    private fun detail(key: String) = detailMap.getOrPut(key) { TrackerDetail() }

    fun observe(f: FrameState): List<Observed> {
        history.add(f)
        history.removeAll { f.time - it.time > WINDOW }
        detailMap.clear()
        val face = ArrayList<String>()
        val hand = ArrayList<String>()
        val scene = ArrayList<String>()
        val bodyItems = ArrayList<String>()
        val around = ArrayList<String>()

        // ---- 사건: 자리를 비웠다 돌아옴
        if (f.face == null && f.hands.isEmpty()) {
            if (absentSince == null) absentSince = f.time
        } else if (f.face != null) {
            absentSince?.let { a ->
                if (f.time - a >= 5) {
                    events.add(Pair("returned", f.time + 6))
                    eventGaps["returned"] = (f.time - a).toInt()
                }
            }
            absentSince = null
        }

        // ---- 화면
        if (f.brightness < DARK) scene.add("dark")
        if (f.brightness > BRIGHT) scene.add("bright")
        if (f.face == null && f.hands.isEmpty()) scene.add("absent")
        if (f.faceCount >= 2) scene.add("people")

        // ---- 얼굴
        f.face?.let { s -> observeFace(f, s, face, bodyItems) }

        // ---- 손
        val sorted = f.hands.sortedByDescending { it.area }.take(2)
        val sidesClear = sorted.size < 2 ||
            (sorted[0].side != sorted[1].side && sorted[0].side.isNotEmpty() && sorted[1].side.isNotEmpty())
        sorted.forEachIndexed { i, h ->
            val id = if (sidesClear && h.side.isNotEmpty()) h.side else "h$i"
            var key = "hand-$id"
            val d = TrackerDetail()
            var shape: String? = null
            if (h.shape != null && h.shape in f.stableShapes && h.shape in HandRules.allShapes) {
                key += "-" + h.shape
                shape = h.shape
                d.weak = h.probability < 0.85
            } else {
                HandRules.fingers(h.joints, f.width, f.height)?.let { fingers ->
                    key += "-f" + fingers.joinToString("") { if (it) "1" else "0" }
                }
            }
            val place = HandRules.place(h, f.face?.measure?.box, f.face?.measure?.eyesRect, f.face?.measure?.mouthRect)
            key += "-" + place.name
            // 움직임: 최근 손 가운데의 좌우 흔들림
            val xs = history.mapNotNull { fr ->
                fr.hands.firstOrNull { it.side == h.side }?.let { hh -> hh.joints.sumOf { it.x } / hh.joints.size }
            }
            var waving = false
            if (xs.size >= WAVE_FRAMES) {
                val range = xs.maxOrNull()!! - xs.minOrNull()!!
                if (range >= 0.06 && turns(xs, 0.015) >= 2) {
                    key += "-wave"
                    waving = true
                }
            }
            hand.add(key)
            d.hand = HandDetail(shape = shape, side = if (sidesClear) h.side else "", place = place.name, waving = waving)
            detailMap[key] = d
        }
        if (sorted.size == 2) {
            val a = sorted[0].joints
            val b = sorted[1].joints
            val near = a.any { p -> b.any { q -> hypot(p.x - q.x, p.y - q.y) < 0.03 } }
            val pair = pairClassifier?.predict(a, b, f.width, f.height)
            if (pair != null) {
                hand.add("two-" + pair.first)
                if (pair.second < 0.85) detail("two-" + pair.first).weak = true
            } else if (near) {
                hand.add("hands-touch")
            }
        }

        // ---- 몸
        if (hand.size >= 2 && hand.take(2).all { it.endsWith("-머리 위") || it.contains("-머리 위-") } && f.body?.armsUp != true) {
            bodyItems.add("arms-up")
        }
        val b = f.body
        if (b != null) {
            if (b.armsUp) bodyItems.add("arms-up")
            if (b.shoulderTilt >= 60 && "lying" !in bodyItems) bodyItems.add("lying")
            else if (b.shoulderTilt >= 30 && b.shoulderTilt < 60) bodyItems.add("lean")
        }

        // ---- 주변: 동물·장면
        f.animals.forEach { around.add("animal-$it") }
        if ("pet" in f.scene && f.animals.isEmpty()) around.add("animal-pet")
        val personVisible = f.face != null || f.hands.isNotEmpty()
        if ("lying" in f.scene && f.face != null && "lying" !in bodyItems) bodyItems.add("lying")
        for (k in f.scene) {
            if (!personVisible && k in PERSON_ONLY_SCENES) continue
            var key = if (!personVisible && k == "eating") "food" else if (!personVisible && k == "drinking") "drink" else k
            if (personVisible && (k == "instrument" || k == "game")) key = k + "2"
            if (key in SCENE_KEYS) around.add("scene-$key")
        }

        // ---- 머리 움직임
        val headFrames = history.asReversed().takeWhile { it.face != null && it.faceCount == 1 }.asReversed()
        val poses = headFrames.mapNotNull { fr -> fr.face?.let { HeadPoseSample(fr.time, it.yaw, it.pitch) } }
        if (f.time - lastHeadMotionAt >= HEAD_MOTION_COOLDOWN) {
            headMotion(poses)?.let { motion ->
                events.add(Pair(motion, f.time + 2.0))
                lastHeadMotionAt = f.time
            }
        }

        // ---- 지속 시간과 변화
        events.removeAll { it.second < f.time }
        eventGaps["returned"]?.let { gap ->
            if (events.any { it.first == "returned" }) detail("returned").gapSeconds = gap else eventGaps.remove("returned")
        }
        val eventItems = events.map { it.first }
        val out = ArrayList<Observed>()
        val keptNow = HashSet<String>()
        val groups = listOf(
            "얼굴" to face, "손" to hand, "몸" to bodyItems, "주변" to around,
            "폰" to f.device, "방금" to eventItems, "화면" to scene,
        )
        for ((name, items) in groups) {
            val instant = name == "방금"
            val slow = name == "주변" || name == "폰"
            for (key in items.distinct()) {
                if (since[key] == null || f.time - (lastSeen[key] ?: 0.0) > (if (slow) 2.5 else 0.8)) since[key] = f.time
                lastSeen[key] = f.time
                val d = f.time - (since[key] ?: f.time)
                if (!instant && d < (if (slow) 2.0 else STEADY)) continue
                keptNow.add(key)
                COUNTABLE.firstOrNull { key.contains(it) }?.let { c ->
                    val list = occurrences.getOrPut(c) { ArrayList() }
                    if (key !in keptBefore && f.time - (list.lastOrNull() ?: -100.0) > 5) list.add(f.time)
                    list.removeAll { f.time - it > 300 }
                    if (list.size >= 2) detail(key).count = list.size
                }
                out.add(Observed(name, key))
            }
        }
        keptBefore = keptNow
        details = HashMap(detailMap)
        return out
    }

    private fun observeFace(f: FrameState, s: FaceState, face: MutableList<String>, bodyItems: MutableList<String>) {
        val r = s.measure.ratios
        val withPose = HashMap(r)
        withPose["yaw"] = s.yaw
        withPose["pitch"] = s.pitch
        withPose["roll"] = s.roll
        if (!s.eyesCovered && !s.mouthCovered && abs(s.yaw) < 25) baseline.add(withPose, f.time)
        val base = baseline.values
        // 인상(분류기)
        for (w in listOf("smile", "frown")) if (w in s.on) {
            face.add("imp-$w")
            if ((s.probs[w] ?: 0.0) < 0.8) detail("imp-$w").weak = true
        }
        // 입
        if (s.mouthCovered) {
            face.add("mouth-covered")
        } else if (!f.speaking) {
            val gap = r["mouthGap"] ?: 0.0
            if (gap >= MOUTH_WIDE) face.add("mouth-wide") else if (gap >= MOUTH_SLIGHT) face.add("mouth-slight")
            if (base != null) {
                val lift = (r["cornerLift"] ?: 0.0) - (base["cornerLift"] ?: 0.0)
                if (lift >= 0.04) face.add("corner-up") else if (lift <= -0.04) face.add("corner-down")
            }
            if ((r["mouthWidth"] ?: 0.0) >= MOUTH_STRETCH) face.add("mouth-stretch")
            val bw = base?.get("mouthWidth")
            val w = r["mouthWidth"]
            if (bw != null && w != null && w <= bw * 0.86 && gap < MOUTH_SLIGHT) face.add("pout")
            val t = f.tongue
            if (t != null && t >= f.tongueThreshold) {
                face.add("tongue")
                if (t < 0.85) detail("tongue").weak = true
            }
        }
        // 눈
        if (s.eyesCovered) {
            face.add("eyes-covered")
            if (eyesCoveredSince == null) eyesCoveredSince = f.time
        } else {
            eyesCoveredSince?.let { c -> if (f.time - c >= 0.8) events.add(Pair("peekaboo", f.time + 4)) }
            eyesCoveredSince = null
            val a = r["eyeOpenLeft"] ?: 0.3
            val b = r["eyeOpenRight"] ?: 0.3
            val ba = base?.get("eyeOpenLeft")
            val bb = base?.get("eyeOpenRight")
            fun level(v: Double, base: Double?): Int {
                if (base == null || base <= 0) return 2
                val k = v / base
                return if (k <= 0.55) 0 else if (k <= 0.78) 1 else 2
            }
            val la = level(a, ba)
            val lb = level(b, bb)
            val closed = "eyes_closed" in s.on
            var oneEye = false
            if (ba != null && bb != null && ba > 0 && bb > 0 && !closed && abs(s.yaw - (base["yaw"] ?: s.yaw)) < TURN_SLIGHT) {
                val ka = a / ba
                val kb = b / bb
                oneEye = minOf(ka, kb) <= 0.75 && maxOf(ka, kb) - minOf(ka, kb) >= 0.2
            }
            if (closed) {
                face.add("eyes-closed")
                if ((s.probs["eyes_closed"] ?: 0.0) < 0.8) detail("eyes-closed").weak = true
            } else if (oneEye) {
                face.add("eye-one")
            } else if (la <= 1 && lb <= 1) {
                face.add("eyes-narrow")
            }
            // 윙크: 한쪽만 감긴 채 2프레임 이상 · 1.5초 안에 다시 뜸
            if (oneEye) {
                if (oneEyeSince == null || f.time - oneEyeLast > 0.5) { oneEyeSince = f.time; oneEyeFrames = 0 }
                oneEyeFrames += 1
                oneEyeLast = f.time
            } else {
                val w = oneEyeSince
                if (w != null && oneEyeFrames >= 2 && f.time - w <= 1.5 && f.time - oneEyeLast <= 0.5 && !closed) {
                    events.removeAll { it.first == "wink" }
                    events.add(Pair("wink", f.time + 4))
                }
                oneEyeSince = null
            }
            // 깜빡임: 두 눈이 평소의 60% 아래로 내려갔다 올라오면 한 번
            if (ba != null && bb != null && ba > 0 && bb > 0) {
                val open = (a / ba + b / bb) / 2 > 0.6
                if (!open && eyesWereOpen) blinkTimes.add(f.time)
                eyesWereOpen = open
                blinkTimes.removeAll { f.time - it > 20 }
                if (blinkTimes.size >= 12) face.add("blink")
            }
            // 시선: 고개는 정면인데 눈동자가 평소 자리에서 옆으로 감
            val g = r["gazeX"]
            val bg = base?.get("gazeX")
            if (g != null && bg != null && abs(g - bg) >= 0.12 && la == 2 && lb == 2 &&
                abs(s.yaw - (base["yaw"] ?: s.yaw)) < TURN_SLIGHT
            ) face.add("gaze")
            // 눈썹: 눈을 뜬 때만
            if (la == 2 && lb == 2 && !closed && base != null) {
                val brow = ((r["browLeft"] ?: 0.0) + (r["browRight"] ?: 0.0)) / 2 -
                    ((base["browLeft"] ?: 0.0) + (base["browRight"] ?: 0.0)) / 2
                if (brow <= -0.05) face.add("brow-down") else if (brow >= 0.06) face.add("brow-up")
            }
        }
        // 고개: 평소 자세와의 차이
        val yaw = s.yaw - (base?.get("yaw") ?: s.yaw)
        val pitch = s.pitch - (base?.get("pitch") ?: s.pitch)
        val roll = s.roll - (base?.get("roll") ?: s.roll)
        if (abs(yaw) >= TURN_MUCH) face.add("turn-much") else if (abs(yaw) >= TURN_SLIGHT) face.add("turn-slight")
        if (pitch >= NOD) face.add("head-down") else if (pitch <= -NOD) face.add("head-up")
        if (abs(s.roll) >= 60) bodyItems.add("lying") else if (abs(roll) >= TILT) face.add("tilt")
        // 거리·위치
        val box = s.measure.box
        if (box.width >= VERY_CLOSE) face.add("very-close") else if (box.width < FAR) face.add("far")
        if (box.minX < 0.02 || box.maxX > 0.98 || box.minY < 0.02 || box.maxY > 0.98) face.add("cut")
        else if (abs(box.midX - 0.5) > 0.28) face.add("edge")
    }

    /** 이 열쇠가 지금 몇 초째 이어지고 있나. */
    fun seconds(key: String, t: Double): Double = since[key]?.let { maxOf(0.0, t - it) } ?: 0.0

    data class HeadPoseSample(val time: Double, val yaw: Double, val pitch: Double)

    companion object {
        /** 두 손 손짓 분류기. 없으면 두 손이 맞닿음만 본다. */
        @Volatile internal var pairClassifier: HandPairClassifier? = null

        const val WINDOW = 1.6
        const val STEADY = 0.6
        /** 손 흔들기를 판단할 최소 프레임 수. iOS 는 8 이다 — Android 는 분석이 초당 5장 안팎이라 1.6초에 6~8장이 모인다. */
        const val WAVE_FRAMES = 6

        const val MOUTH_SLIGHT = 0.10
        const val MOUTH_WIDE = 0.38
        const val MOUTH_STRETCH = 0.93
        const val TURN_SLIGHT = 15.0
        const val TURN_MUCH = 30.0
        const val NOD = 15.0
        const val TILT = 15.0
        /** 얼굴 너비 ÷ 화면 너비. iOS 는 0.45 — MediaPipe 얼굴 상자(점 범위)가 Apple 얼굴 상자보다 좁아 낮췄다. */
        const val VERY_CLOSE = 0.35
        const val FAR = 0.10
        /** 끄덕임·도리도리를 다시 알리기까지. iOS 는 2초 — 여러 번 끄덕이면 놓쳐서 줄였다. */
        const val HEAD_MOTION_COOLDOWN = 1.0
        /** 끄덕임 각도(도). iOS 는 10. */
        const val NOD_AMPLITUDE = 7.0
        /** 도리도리 각도(도). iOS 는 14. */
        const val SHAKE_AMPLITUDE = 10.0
        const val DARK = 45.0
        const val BRIGHT = 215.0

        val COUNTABLE = listOf("mouth-wide", "eyes-closed", "tongue", "arms-up", "wave", "returned", "wink")
        private val PERSON_ONLY_SCENES = setOf("vehicle", "brushing", "makeup", "phone2", "headphones", "cooking", "smoking")
        private val SCENE_KEYS = setOf(
            "food", "drink", "outdoor", "car", "book", "instrument", "game", "eating", "drinking", "outdoors", "vehicle",
            "brushing", "phone2", "makeup", "headphones", "cooking", "smoking", "instrument2", "game2",
        )

        /** 값이 방향을 바꾼 횟수. step 보다 작은 떨림은 세지 않는다. */
        fun turns(v: List<Double>, step: Double): Int {
            var count = 0
            var dir = 0
            var anchor = v[0]
            for (x in v.drop(1)) {
                if (dir >= 0 && x < anchor - step) { if (dir != 0) count += 1; dir = -1; anchor = x }
                else if (dir <= 0 && x > anchor + step) { if (dir != 0) count += 1; dir = 1; anchor = x }
                else if ((dir > 0 && x > anchor) || (dir < 0 && x < anchor)) anchor = x
            }
            return count
        }

        /**
         * 연속 궤적: 출발 자세 → 충분히 움직임 → 복귀(한 번), 또는 위아래·좌우로 여러 번 오감. `nod` · `shake` · null.
         * 숙인 채 머무는 것은 끄덕임이 아니다.
         */
        fun headMotion(samples: List<HeadPoseSample>): String? {
            if (samples.size < 5) return null
            val first = samples.first()
            val last = samples.last()
            val span = last.time - first.time
            if (span < 0.4 || span > 1.6) return null
            for (i in 1 until samples.size) {
                if (samples[i].time - samples[i - 1].time > 0.35 || samples[i].time <= samples[i - 1].time) return null
            }
            fun smooth(values: List<Double>) = values.indices.map { i ->
                val lo = maxOf(0, i - 1)
                val hi = minOf(values.size - 1, i + 1)
                values.subList(lo, hi + 1).sum() / (hi - lo + 1)
            }
            val yaw = smooth(samples.map { it.yaw })
            val pitch = smooth(samples.map { it.pitch })
            fun cycle(main: List<Double>, other: List<Double>, threshold: Double): Boolean {
                val origin = (main[0] + main[1]) / 2
                val peak = main.indices.maxByOrNull { abs(main[it] - origin) } ?: return false
                if (peak < 2 || peak > main.size - 3) return false
                val amplitude = abs(main[peak] - origin)
                if (amplitude < threshold || abs(main.last() - origin) > amplitude * 0.4 ||
                    samples[peak].time - first.time < 0.15 || last.time - samples[peak].time < 0.15
                ) return false
                val nearPeak = main.indices.filter { abs(main[it] - origin) >= amplitude * 0.8 }
                if (nearPeak.isNotEmpty() && samples[nearPeak.last()].time - samples[nearPeak.first()].time >= 0.25) return false
                return (other.maxOrNull()!! - other.minOrNull()!!) <= amplitude * 0.8
            }
            fun range(v: List<Double>) = v.maxOrNull()!! - v.minOrNull()!!
            // 여러 번: 방향이 두 번 이상 바뀌고(내렸다-올렸다-내림), 다른 축보다 크게 움직였다.
            // 초당 4~5장에서는 한 번 오가는 데 2~3장뿐이라 평활하면 납작해진다 — 원래 각도로 본다.
            fun repeated(main: List<Double>, other: List<Double>, threshold: Double): Boolean {
                val amplitude = range(main)
                return amplitude >= threshold && range(other) <= amplitude * 0.8 && turns(main, threshold * 0.35) >= 2
            }
            val rawYaw = samples.map { it.yaw }
            val rawPitch = samples.map { it.pitch }
            if (cycle(pitch, yaw, NOD_AMPLITUDE) || repeated(rawPitch, rawYaw, NOD_AMPLITUDE)) return "nod"
            if (cycle(yaw, pitch, SHAKE_AMPLITUDE) || repeated(rawYaw, rawPitch, SHAKE_AMPLITUDE)) return "shake"
            return null
        }
    }
}

package com.dokilabs.android.observation

import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.hypot
import kotlin.math.max

/** 손 하나(iOS `Hand`). 관절은 Vision 좌표(0~1, 아래가 0), MediaPipe 순서 21개. */
class Hand(
    val joints: List<VPoint>,
    /** 굳기 전 이 프레임의 모양(`v_sign` …). null 이면 모름. */
    val shape: String?,
    /** 그 모양의 분류기 확률. 규칙으로 정한 모양은 1. */
    val probability: Double,
    /** "왼손" · "오른손" · "" — 사람 기준. */
    val side: String,
    val area: Double,
)

/** 손이 얼굴의 어디에 있나(iOS `HandPlace`). */
class HandPlace(val name: String, val touching: Boolean, val dx: Double, val dy: Double)

/** iOS `HandRules` 중 MediaPipe 관절에 그대로 통하는 규칙. */
object HandRules {
    /** 굳힐 수 있는 손 모양 전부(iOS `allShapes`). */
    val allShapes = listOf(
        "thumbs_up", "thumbs_down", "v_sign", "hand_raised", "fist", "point", "middle_finger", "heart", "ok",
        "pinky", "call", "rock", "gun", "l_sign",
    )

    /**
     * 손가락 하트(한 손). iOS 도 학습 자료가 없어 규칙뿐이다. 조건은 iOS `ruleShape` 와 같은 모양이고 문턱은 MediaPipe 관절에
     * 맞춰 다시 잡았다(2026-10-14): 하트 사진 15개 중 14개, HaGRID 다른 손 12,394개 중 0.32%(물건 쥔 손 0/372).
     * iOS 문턱 그대로는 MediaPipe 에서 11/15, 1.06%(물건 쥔 손 83개)였다.
     * 엄지는 확실히 펴고, 검지는 반쯤 세워 엄지와 가깝고, 나머지 셋은 확실히 말려 있다.
     */
    fun fingerHeart(j: List<VPoint>, width: Int, height: Int): Boolean {
        if (j.size != 21) return false
        val p = j.map { Pair(it.x * width, (1 - it.y) * height) }
        fun d(a: Int, b: Int) = hypot(p[a].first - p[b].first, p[a].second - p[b].second)
        fun reach(tip: Int, pip: Int): Double {
            val b = d(pip, 0)
            return if (b > 0) d(tip, 0) / b else 0.0
        }
        val s = max(d(0, 9), 1e-6)
        val middle = reach(12, 10)
        val ring = reach(16, 14)
        val pinky = reach(20, 18)
        val pinch = d(4, 8) / s
        val t17 = d(4, 17)
        val m17 = d(5, 17)
        val k0 = d(5, 0)
        if (k0 <= 0) return false
        val indexHalf = d(8, 0) / k0
        return t17 > m17 * 1.4 && indexHalf in 1.1..1.8 && pinch <= 0.9 &&
            middle < 0.8 && ring < 0.8 && pinky < 0.8
    }

    /**
     * 손가락 하트 — MediaPipe 3D 관절(world, 미터) 판. 손바닥이 카메라 쪽으로 눕으면 2D 비율이 크게 틀어져
     * (웹캠 실측 48장 전부 2D 규칙 탈락) 3D 길이로 본다. 엄지 끝이 검지 둘째·셋째 마디에 붙고, 검지는 반쯤 서서
     * 가운뎃손가락과 떨어지고, 나머지 셋은 말려 있다. 웹캠 하트 48/48, 하트 사진 12/15,
     * HaGRID 다른 손 12,515개 중 분류기가 모를 때 0.05%(2D 규칙과 함께 써도 0.20%).
     */
    fun fingerHeart3d(w: List<DoubleArray>): Boolean {
        if (w.size != 21) return false
        fun d(a: Int, b: Int): Double {
            val x = w[a][0] - w[b][0]; val y = w[a][1] - w[b][1]; val z = w[a][2] - w[b][2]
            return kotlin.math.sqrt(x * x + y * y + z * z)
        }
        val palm = max(d(0, 9), 1e-6)
        fun reach(tip: Int, pip: Int) = d(tip, 0) / max(d(pip, 0), 1e-6)
        val cross = minOf(d(4, 6), d(4, 7)) / palm
        val index = d(8, 0) / max(d(5, 0), 1e-6)
        val thumb = d(4, 17) / max(d(5, 17), 1e-6)
        return cross <= 0.5 && index in 0.85..1.6 && thumb >= 1.3 &&
            reach(12, 10) < 0.8 && reach(16, 14) < 0.8 && reach(20, 18) < 0.85 && d(8, 12) / palm >= 0.35
    }

    /**
     * 손이 얼굴의 어디에 있나(사실만). 관절이 얼굴 상자(조금 넓힌 것) 안에 3개 이상이면 닿음 —
     * 어느 부위인지는 안에 든 관절들의 가운데로 정한다. 아니면 얼굴에서 얼마나 떨어졌나로 근처 자리를 정한다.
     */
    fun place(hand: Hand, face: VRect?, eyes: VRect?, mouth: VRect?): HandPlace {
        val pts = hand.joints
        val cx = pts.sumOf { it.x } / pts.size
        val cy = pts.sumOf { it.y } / pts.size
        if (face == null) return HandPlace("얼굴 없이 손만", touching = false, dx = 0.0, dy = 0.0)
        val dx = (cx - face.midX) / face.width
        val dy = (cy - face.midY) / face.height
        val grown = face.inset(-face.width * 0.08, -face.height * 0.08)
        val inFace = pts.filter(grown::contains)
        if (inFace.size >= 3) {
            val q = VPoint(inFace.sumOf { it.x } / inFace.size, inFace.sumOf { it.y } / inFace.size)
            val name = when {
                eyes != null && eyes.contains(q) -> "눈"
                mouth != null && mouth.inset(-mouth.width * 0.2, -mouth.height * 0.3).contains(q) -> "코·입"
                eyes != null && q.y > eyes.maxY -> "이마"
                mouth != null && q.y < mouth.minY -> "턱"
                else -> "볼"
            }
            return HandPlace(name, touching = true, dx = dx, dy = dy)
        }
        val name = when {
            dy > 0.75 && abs(dx) < 1.2 -> "머리 위"
            abs(dx) >= 0.55 && abs(dx) < 1.0 && dy > -0.3 && dy < 0.5 -> "귀 옆"
            abs(dx) < 0.7 && dy <= -0.55 && dy > -1.3 -> "턱 아래"
            abs(dx) < 1.8 && dy > -0.8 -> "얼굴 옆"
            else -> "몸 앞"
        }
        return HandPlace(name, touching = false, dx = dx, dy = dy)
    }

    /** 손 관절이 이 영역 안에 몇 개 있나. */
    fun covering(hands: List<Hand>, rect: VRect): Int = hands.sumOf { h -> h.joints.count(rect::contains) }

    /** 손가락 다섯(엄지·검지·중지·약지·새끼)이 각각 펴졌나(iOS `fingers`). 모양을 모를 때 열쇠를 가르는 데만 쓴다. */
    fun fingers(j: List<VPoint>, width: Int, height: Int): List<Boolean>? {
        if (j.size != 21) return null
        val p = j.map { Pair(it.x * width, (1 - it.y) * height) }
        fun d(a: Int, b: Int) = hypot(p[a].first - p[b].first, p[a].second - p[b].second)
        val s = max(d(0, 9), 1e-6)
        fun out(tip: Int, pip: Int) = d(tip, 0) > d(pip, 0) * 1.2
        val thumb = d(4, 17) > d(5, 17) * 1.2 && d(4, 5) > s * 0.35
        return listOf(thumb, out(8, 6), out(12, 10), out(16, 14), out(20, 18))
    }
}

/**
 * 두 손 손짓 분류기(iOS `HandClassifier` 의 두 손 쓰임). 입력은 iOS `pairFeatures` 와 같은 110개.
 * 가중치는 MediaPipe 관절로 다시 학습한 `hand_pair_v1.json`(training/pair_train.py).
 */
internal class HandPairClassifier private constructor(model: JSONObject) {
    private val classes = model.getJSONArray("classes").let { a -> List(a.length()) { a.getString(it) } }
    private val mean = numbers(model.getJSONArray("mean"))
    private val std = numbers(model.getJSONArray("std"))
    private val threshold = model.getDouble("threshold")
    private val maxWrist = model.optDouble("max_wrist", Double.MAX_VALUE)
    private val layers: List<Pair<Array<DoubleArray>, DoubleArray>> = model.getJSONArray("layers").let { array ->
        List(array.length()) { k ->
            val layer = array.getJSONObject(k)
            val w = layer.getJSONArray("w")
            Pair(Array(w.length()) { numbers(w.getJSONArray(it)) }, numbers(layer.getJSONArray("b")))
        }
    }

    companion object {
        fun fromJson(json: String) = HandPairClassifier(JSONObject(json))
        private fun numbers(a: JSONArray) = DoubleArray(a.length()) { a.getDouble(it) }
        private val TIPS = intArrayOf(4, 8, 12, 16, 20)

        /** 두 손목의 가운데가 (0,0), 두 손 크기의 평균이 1, 사진에서 왼쪽 손이 먼저. 관절 84 + 손끝 사이 25 + 손목 사이 1. */
        fun features(j1: List<VPoint>, j2: List<VPoint>, width: Int, height: Int): DoubleArray? {
            if (j1.size != 21 || j2.size != 21) return null
            var a = j1.map { Pair(it.x * width, (1 - it.y) * height) }
            var b = j2.map { Pair(it.x * width, (1 - it.y) * height) }
            if (a[0].first > b[0].first) { val t = a; a = b; b = t }
            fun dist(p: Pair<Double, Double>, q: Pair<Double, Double>) = hypot(p.first - q.first, p.second - q.second)
            val ox = (a[0].first + b[0].first) / 2
            val oy = (a[0].second + b[0].second) / 2
            val scale = max((dist(a[0], a[9]) + dist(b[0], b[9])) / 2, 1e-6)
            val qa = a.map { Pair((it.first - ox) / scale, (it.second - oy) / scale) }
            val qb = b.map { Pair((it.first - ox) / scale, (it.second - oy) / scale) }
            val out = ArrayList<Double>(110)
            (qa + qb).forEach { out.add(it.first); out.add(it.second) }
            for (i in TIPS) for (k in TIPS) out.add(dist(qa[i], qb[k]))
            out.add(dist(qa[0], qb[0]))
            return out.toDoubleArray()
        }
    }

    /** (손짓, 확률) — `heart` · `holy` · `timeout` · `xsign` · `frame`. 없거나 문턱 아래면 null. */
    fun predict(j1: List<VPoint>, j2: List<VPoint>, width: Int, height: Int): Pair<String, Double>? {
        val x = features(j1, j2, width, height) ?: return null
        if (x.last() > maxWrist) return null      // 두 손이 멀리 떨어져 있다(두 팔을 든 자세 등)
        var v = DoubleArray(x.size) { (x[it] - mean[it]) / std[it] }
        layers.forEachIndexed { k, (weights, bias) ->
            val next = bias.copyOf()
            for (j in next.indices) {
                val row = weights[j]
                for (i in v.indices) next[j] += row[i] * v[i]
                if (k < layers.size - 1) next[j] = max(0.0, next[j])
            }
            v = next
        }
        val peak = v.maxOrNull() ?: return null
        val e = v.map { exp(it - peak) }
        val total = e.sum()
        val best = e.indices.maxByOrNull { e[it] } ?: return null
        val p = e[best] / total
        val name = classes[best]
        return if (name != "none" && p >= threshold) Pair(name, p) else null
    }
}

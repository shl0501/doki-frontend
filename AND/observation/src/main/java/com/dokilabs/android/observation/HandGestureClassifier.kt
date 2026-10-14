package com.dokilabs.android.observation

import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.exp
import kotlin.math.hypot
import kotlin.math.max

/**
 * MediaPipe 손 관절 21점 → 57개 특징 → 작은 신경망(v2). 시험실(android-lab `MediaPipeHandGesture`)과 같은 계산이다.
 *
 * 좌우 손을 맞춰 뒤집어 특징을 만들기 때문에 입력 영상이 거울상이어도 결과는 같다.
 */
internal class HandGestureClassifier private constructor(model: JSONObject) {
    data class Point(val x: Float, val y: Float)

    private val classes = model.getJSONArray("classes").let { a -> List(a.length()) { a.getString(it) } }
    private val mean = numbers(model.getJSONArray("mean"))
    private val std = numbers(model.getJSONArray("std"))
    private val threshold = model.getDouble("threshold")
    private val thresholds = model.optJSONObject("thresholds")
    private val layers: List<Pair<Array<DoubleArray>, DoubleArray>> =
        model.getJSONArray("layers").let { array ->
            List(array.length()) { k ->
                val layer = array.getJSONObject(k)
                val w = layer.getJSONArray("w")
                Pair(Array(w.length()) { numbers(w.getJSONArray(it)) }, numbers(layer.getJSONArray("b")))
            }
        }

    companion object {
        fun fromJson(json: String) = HandGestureClassifier(JSONObject(json))

        private fun numbers(a: JSONArray) = DoubleArray(a.length()) { a.getDouble(it) }

        /** MediaPipe 정규 좌표(왼쪽 위 원점, 표준 21점 순서). */
        fun features(points: List<Point>, width: Int, height: Int): DoubleArray? {
            if (points.size != 21 || width <= 0 || height <= 0) return null
            val xy = points.map { Pair(it.x.toDouble() * width, it.y.toDouble() * height) }
            val origin = xy[0]
            val scale = max(hypot(xy[9].first - origin.first, xy[9].second - origin.second), 1e-6)
            var q = xy.map { Pair((it.first - origin.first) / scale, (it.second - origin.second) / scale) }
            if (q[1].first < q[17].first) q = q.map { Pair(-it.first, it.second) }
            fun distance(a: Int, b: Int) = hypot(q[a].first - q[b].first, q[a].second - q[b].second)
            val tips = listOf(4, 8, 12, 16, 20)
            val middles = listOf(2, 6, 10, 14, 18)
            val out = ArrayList<Double>(57)
            q.forEach { out.add(it.first); out.add(it.second) }
            tips.indices.forEach { i -> out.add(distance(tips[i], 0) / max(distance(middles[i], 0), 1e-6)) }
            tips.indices.forEach { i -> (i + 1 until tips.size).forEach { j -> out.add(distance(tips[i], tips[j])) } }
            return out.toDoubleArray()
        }
    }

    /** (손 모양 이름, 확률). 문턱을 못 넘거나 `other` 면 null — 손은 보이지만 모양은 모른다. */
    fun classify(points: List<Point>, width: Int, height: Int): Pair<String, Double>? {
        val x = features(points, width, height) ?: return null
        if (x.size != mean.size || x.size != std.size) return null
        var values = DoubleArray(x.size) { (x[it] - mean[it]) / std[it] }
        layers.forEachIndexed { k, (weights, bias) ->
            val next = bias.copyOf()
            for (j in next.indices) {
                val row = weights[j]
                for (i in values.indices) next[j] += row[i] * values[i]
                if (k < layers.size - 1) next[j] = max(0.0, next[j])
            }
            values = next
        }
        val peak = values.maxOrNull() ?: return null
        val exponentials = values.map { exp(it - peak) }
        val total = exponentials.sum()
        var best = -1
        for (i in classes.indices) if (best < 0 || exponentials[i] > exponentials[best]) best = i
        if (best < 0) return null
        val name = classes[best]
        val probability = exponentials[best] / total
        val needed = thresholds?.optDouble(name, threshold) ?: threshold
        if (name == "other" || probability < needed) return null
        // 검지 자세를 가운뎃손가락으로 읽는 오인식 — 관절 모양이 맞지 않으면 버린다(시험실과 같다).
        if (name == "middle_finger" && x[44] <= x[43] + 0.15) return null
        return Pair(name, probability)
    }
}

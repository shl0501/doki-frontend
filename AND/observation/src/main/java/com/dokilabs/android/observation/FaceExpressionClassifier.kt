package com.dokilabs.android.observation

import org.json.JSONObject
import kotlin.math.exp

/** MediaPipe 얼굴 blendshape 52개 → 표정 4종(웃음·입 벌림·눈 감음·찡그림)의 로지스틱 회귀(v2). */
internal class FaceExpressionClassifier private constructor(model: JSONObject) {
    private val names = model.getJSONArray("names").let { a -> List(a.length()) { a.getString(it) } }
    private val mean = model.getJSONArray("mean").let { a -> DoubleArray(a.length()) { a.getDouble(it) } }
    private val std = model.getJSONArray("std").let { a -> DoubleArray(a.length()) { a.getDouble(it) } }
    private val heads: Map<String, Pair<DoubleArray, Double>>
    /** 표정마다 켜는 문턱(검증 자료에서 헛짚음 5% 이하로 맞춘 값). */
    val thresholds: Map<String, Double>

    init {
        val t = model.getJSONObject("thresholds")
        thresholds = t.keys().asSequence().associateWith { t.getDouble(it) }
        val h = model.getJSONObject("heads")
        heads = thresholds.keys.associateWith { word ->
            val head = h.getJSONObject(word)
            val w = head.getJSONArray("w")
            Pair(DoubleArray(w.length()) { w.getDouble(it) }, head.getDouble("b"))
        }
    }

    companion object {
        fun fromJson(json: String) = FaceExpressionClassifier(JSONObject(json))
    }

    /** 표정마다 확률(0~1). 점수표에 필요한 blendshape 가 없으면 null. */
    fun probabilities(scores: Map<String, Float>): Map<String, Double>? {
        if (!names.all { it in scores }) return null
        val input = DoubleArray(names.size) { i -> (scores.getValue(names[i]) - mean[i]) / std[i] }
        return heads.mapValues { (_, head) ->
            var z = head.second
            for (i in input.indices) z += head.first[i] * input[i]
            1.0 / (1.0 + exp(-z))
        }
    }
}

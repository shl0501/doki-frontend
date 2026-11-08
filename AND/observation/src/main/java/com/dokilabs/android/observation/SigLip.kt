package com.dokilabs.android.observation

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.content.Context
import android.graphics.Bitmap
import org.json.JSONObject
import java.io.File
import java.nio.FloatBuffer
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/**
 * SigLIP2 B/16 이미지 인코더(int8 ONNX, 94MB) — iOS 의 Core ML 8비트 모델과 같은 가중치(open_clip ViT-B-16-SigLIP2/webli).
 * 사진 40장에서 iOS 출력과의 코사인 평균 0.977, 상황 판정이 같은 사진 39/40.
 *
 * 조각을 224x224 로 눌러(iOS scaleFill 과 같다) 넣고, 길이 1 로 맞춘 768차원 임베딩을 낸다.
 * 모델은 처음 한 번 앱 저장소로 복사해 파일에서 연다(94MB 를 메모리에 두 벌 올리지 않으려고).
 */
internal class SigLipEncoder private constructor(private val env: OrtEnvironment, private val session: OrtSession) : AutoCloseable {
    companion object {
        private const val ASSET = "siglip2_b16_image_int8.onnx"
        private const val SIZE = 224

        /**
         * 32비트 프로세스(armeabi-v7a)에서는 onnxruntime 이 이 모델로 세션을 만들다 SIGBUS 로 앱째 죽는다
         * (Play vitals 1.0.49~1.0.60 비정상 종료 1위, Redmi 9A/9C·vivo·itel 같은 32비트 폰). 네이티브 크래시라
         * runCatching 으로 못 막으니 열기 전에 거른다. 장면·혀·고양이/강아지 보조 판정만 빠지고 나머지 관찰은 그대로다.
         */
        fun isSupported(): Boolean = android.os.Process.is64Bit()

        fun load(context: Context): SigLipEncoder {
            val file = File(context.filesDir, "observation/$ASSET")
            val expected = context.assets.openFd(ASSET).use { it.length }.takeIf { it > 0 }
            if (!file.exists() || (expected != null && file.length() != expected)) {
                file.parentFile?.mkdirs()
                val tmp = File(file.parentFile, "$ASSET.tmp")
                context.assets.open(ASSET).use { input -> tmp.outputStream().use { input.copyTo(it, 1 shl 20) } }
                tmp.renameTo(file)
            }
            val env = OrtEnvironment.getEnvironment()
            val options = OrtSession.SessionOptions().apply { setIntraOpNumThreads(2) }
            return SigLipEncoder(env, env.createSession(file.absolutePath, options))
        }

        /** 얼굴 상자(Vision 좌표) → 자를 자리(픽셀, 위가 0). 얼굴 상자의 1.6배(iOS faceScale). */
        fun faceRect(box: VRect, width: Int, height: Int): IntArray? {
            val side = max(box.width * width, box.height * height) * 1.6
            val cx = box.midX * width
            val cy = (1 - box.midY) * height
            val left = max(0.0, cx - side / 2)
            val top = max(0.0, cy - side / 2)
            val right = min(width.toDouble(), cx + side / 2)
            val bottom = min(height.toDouble(), cy + side / 2)
            if (right - left <= 8 || bottom - top <= 8) return null
            return intArrayOf(left.toInt(), top.toInt(), (right - left).toInt(), (bottom - top).toInt())
        }
    }

    /** [rect] = (left, top, width, height) 픽셀. null 이면 사진 전체. */
    fun embed(bitmap: Bitmap, rect: IntArray? = null): DoubleArray? {
        val crop = if (rect == null) bitmap else Bitmap.createBitmap(bitmap, rect[0], rect[1], rect[2], rect[3])
        val scaled = Bitmap.createScaledBitmap(crop, SIZE, SIZE, true)
        val pixels = IntArray(SIZE * SIZE)
        scaled.getPixels(pixels, 0, SIZE, 0, 0, SIZE, SIZE)
        if (scaled !== crop) scaled.recycle()
        if (crop !== bitmap) crop.recycle()
        val plane = SIZE * SIZE
        val input = FloatBuffer.allocate(3 * plane)
        for (i in 0 until plane) {
            val c = pixels[i]
            input.put(i, (((c shr 16) and 0xff) / 255f - 0.5f) / 0.5f)
            input.put(plane + i, (((c shr 8) and 0xff) / 255f - 0.5f) / 0.5f)
            input.put(2 * plane + i, ((c and 0xff) / 255f - 0.5f) / 0.5f)
        }
        OnnxTensor.createTensor(env, input, longArrayOf(1, 3, SIZE.toLong(), SIZE.toLong())).use { tensor ->
            session.run(mapOf("pixels" to tensor)).use { result ->
                @Suppress("UNCHECKED_CAST")
                val out = (result[0].value as Array<FloatArray>)[0]
                var norm = 0.0
                for (v in out) norm += v * v
                norm = sqrt(norm)
                if (norm <= 0) return null
                return DoubleArray(out.size) { out[it] / norm }
            }
        }
    }

    override fun close() = session.close()
}

/** SigLIP2 임베딩 위의 예/아니오 분류기 하나(iOS `PrintHead`, 예: 혀 내밀기 tongue_model.json). */
internal class PrintHead private constructor(json: JSONObject) {
    val threshold = json.getDouble("threshold")
    private val mean = doubles(json, "mean")
    private val std = doubles(json, "std")
    private val w = doubles(json, "w")
    private val b = json.getDouble("b")

    companion object {
        fun fromJson(text: String) = PrintHead(JSONObject(text))
        internal fun doubles(o: JSONObject, key: String) = o.getJSONArray(key).let { a -> DoubleArray(a.length()) { a.getDouble(it) } }
    }

    fun score(x: DoubleArray): Double? {
        if (x.size != w.size) return null
        var s = b
        for (i in x.indices) s += (x[i] - mean[i]) / std[i] * w[i]
        return 1 / (1 + exp(-s))
    }
}

/**
 * 화면 전체의 SigLIP2 임베딩 → 상황 낱말(iOS `SceneTable`, scene_words.json 그대로).
 * 실제 사진으로 학습한 분류기가 있는 낱말은 그것을, 없는 낱말은 문장 임베딩과의 비교를 쓴다.
 */
internal class SceneTable private constructor(json: JSONObject) {
    private val scale = json.getDouble("scale")
    private val bias = json.getDouble("bias")
    private val words: Map<String, DoubleArray> = json.getJSONObject("words").let { o ->
        o.keys().asSequence().associateWith { k -> o.getJSONArray(k).let { a -> DoubleArray(a.length()) { a.getDouble(it) } } }
    }
    private val thresholds: Map<String, Double> = json.optJSONObject("thresholds")?.let { o ->
        o.keys().asSequence().associateWith { o.getDouble(it) }
    }.orEmpty()
    private val heads: Map<String, Head> = json.optJSONObject("heads")?.let { o ->
        o.keys().asSequence().associateWith { k ->
            val h = o.getJSONObject(k)
            Head(PrintHead.doubles(h, "mean"), PrintHead.doubles(h, "std"), PrintHead.doubles(h, "w"), h.getDouble("b"), h.getDouble("threshold"))
        }
    }.orEmpty()

    private class Head(val mean: DoubleArray, val std: DoubleArray, val w: DoubleArray, val b: Double, val threshold: Double)

    companion object {
        fun fromJson(text: String) = SceneTable(JSONObject(text))
        private const val DEFAULT_THRESHOLD = 0.03
    }

    fun words(e: DoubleArray): List<String> = (words.keys + heads.keys).mapNotNull { key ->
        val h = heads[key]
        if (h != null && h.w.size == e.size) {
            var s = h.b
            for (i in e.indices) s += (e[i] - h.mean[i]) / h.std[i] * h.w[i]
            return@mapNotNull if (1 / (1 + exp(-s)) >= h.threshold) key else null
        }
        val t = words[key] ?: return@mapNotNull null
        if (t.size != e.size) return@mapNotNull null
        var cos = 0.0
        for (i in e.indices) cos += e[i] * t[i]
        if (1 / (1 + exp(-(scale * cos + bias))) >= (thresholds[key] ?: DEFAULT_THRESHOLD)) key else null
    }.sorted()
}

/**
 * 고양이·강아지(iOS 는 Apple 동물 인식 VNRecognizeAnimalsRequest). Android 에는 같은 것이 없어서 SigLIP2 문장 임베딩과
 * 비교한다(animal_words.json, 학습 없음). 문턱은 반려동물 사진 66장·셀카 189장에서 셀카 헛짚음 2% 이하로 골랐다(맞힘 65%).
 */
internal class AnimalTable private constructor(json: JSONObject) {
    private val scale = json.getDouble("scale")
    private val bias = json.getDouble("bias")
    private val threshold = json.getDouble("threshold")
    private val words: Map<String, DoubleArray> = json.getJSONObject("words").let { o ->
        o.keys().asSequence().associateWith { k -> o.getJSONArray(k).let { a -> DoubleArray(a.length()) { a.getDouble(it) } } }
    }

    companion object {
        fun fromJson(text: String) = AnimalTable(JSONObject(text))
    }

    fun animals(e: DoubleArray): List<String> = words.mapNotNull { (key, t) ->
        if (t.size != e.size) return@mapNotNull null
        var cos = 0.0
        for (i in e.indices) cos += e[i] * t[i]
        if (1 / (1 + exp(-(scale * cos + bias))) >= threshold) key else null
    }.sorted()
}

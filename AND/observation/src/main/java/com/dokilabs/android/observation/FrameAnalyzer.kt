package com.dokilabs.android.observation

import android.content.Context
import android.graphics.Bitmap
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.vision.core.RunningMode
import com.google.mediapipe.tasks.vision.facelandmarker.FaceLandmarker
import com.google.mediapipe.tasks.vision.handlandmarker.HandLandmarker
import com.google.mediapipe.tasks.vision.poselandmarker.PoseLandmarker
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.max

/** 얼굴 하나를 읽은 것. 확률은 부드럽게 섞기 전 값이다. */
class FaceReading(
    val measure: FaceMeasure,
    val probabilities: Map<String, Double>,
    val yaw: Double,
    val pitch: Double,
    val roll: Double,
)

/** 프레임 한 장을 읽은 결과(iOS `Reading`). 사진·좌표 원본은 담지 않고, 규칙에 필요한 값만 남긴다. */
class FrameReading(
    val faceCount: Int,
    val face: FaceReading?,
    val hands: List<Hand>,
    /** 0~255 평균 밝기. */
    val brightness: Double,
    val body: BodyState?,
    val width: Int,
    val height: Int,
    /** 혀 내밀기 확률(SigLIP2, 입이 화면 안에 있을 때만). */
    val tongue: Double? = null,
    val tongueThreshold: Double = 0.5,
    /** 상황 낱말(SigLIP2, 10장마다 새로). */
    val scene: List<String> = emptyList(),
    /** "cat" · "dog". */
    val animals: List<String> = emptyList(),
) {
    val personVisible: Boolean get() = face != null || hands.isNotEmpty()
}

/**
 * 프레임 한 장을 폰 안에서 읽는다(iOS `Engine.analyze` 대응). 카메라도 네트워크도 열지 않는다.
 *
 * 매 프레임: 얼굴 점·회전·표정 확률, 손 관절·좌우·모양, 밝기. 몸 관절은 3장마다(iOS 와 같다).
 */
internal class FrameAnalyzer(context: Context) : AutoCloseable {
    private val hand = HandGestureClassifier.fromJson(asset(context, "hand_gesture_v2.json"))
    private val face = FaceExpressionClassifier.fromJson(asset(context, "face_expression_v2.json"))
    private val hands = HandLandmarker.createFromOptions(
        context,
        HandLandmarker.HandLandmarkerOptions.builder()
            .setBaseOptions(BaseOptions.builder().setModelAssetPath("hand_landmarker.task").build())
            .setNumHands(2)
            .setRunningMode(RunningMode.IMAGE)
            .build(),
    )
    private val faces = FaceLandmarker.createFromOptions(
        context,
        FaceLandmarker.FaceLandmarkerOptions.builder()
            .setBaseOptions(BaseOptions.builder().setModelAssetPath("face_landmarker.task").build())
            .setRunningMode(RunningMode.IMAGE)
            .setNumFaces(2)
            .setOutputFaceBlendshapes(true)
            .setOutputFacialTransformationMatrixes(true)
            .build(),
    )
    private val poses = PoseLandmarker.createFromOptions(
        context,
        PoseLandmarker.PoseLandmarkerOptions.builder()
            .setBaseOptions(BaseOptions.builder().setModelAssetPath("pose_landmarker_lite.task").build())
            .setRunningMode(RunningMode.IMAGE)
            .setNumPoses(1)
            .build(),
    )
    private var frame = 0
    private var lastBody: BodyState? = null
    // SigLIP2 는 무겁다(94MB). 못 읽어도 나머지 관찰은 그대로 돈다. 32비트 기기는 열지 않는다(SigLipEncoder.isSupported).
    private val siglip: SigLipEncoder? = if (!SigLipEncoder.isSupported()) {
        android.util.Log.i("doki.camera", "siglip skipped on 32-bit process")
        null
    } else {
        runCatching { SigLipEncoder.load(context) }
            .onFailure { android.util.Log.w("doki.camera", "siglip unavailable", it) }.getOrNull()
    }
    private val tongueHead = siglip?.let { runCatching { PrintHead.fromJson(asset(context, "tongue_model.json")) }.getOrNull() }
    private val sceneTable = siglip?.let { runCatching { SceneTable.fromJson(asset(context, "scene_words.json")) }.getOrNull() }
    private val animalTable = siglip?.let { runCatching { AnimalTable.fromJson(asset(context, "animal_words.json")) }.getOrNull() }
    private var lastFaceEmbedding: DoubleArray? = null
    private var faceEmbeddingFrame = -100
    private var lastScene: List<String> = emptyList()
    private var lastAnimals: List<String> = emptyList()

    init {
        ObservationTracker.pairClassifier = HandPairClassifier.fromJson(asset(context, "hand_pair_v1.json"))
    }

    /** 표정마다 켜는 문턱. */
    val faceThresholds: Map<String, Double> get() = face.thresholds

    fun analyze(bitmap: Bitmap): FrameReading {
        frame += 1
        val w = bitmap.width
        val h = bitmap.height
        val image = BitmapImageBuilder(bitmap).build()

        val faceResult = faces.detect(image)
        val allFaces = faceResult.faceLandmarks()
        var faceReading: FaceReading? = null
        if (allFaces.isNotEmpty()) {
            // 가장 큰 얼굴(iOS FaceFeatures.largest)
            val index = allFaces.indices.maxByOrNull { i ->
                val pts = allFaces[i]
                (pts.maxOf { it.x() } - pts.minOf { it.x() }) * (pts.maxOf { it.y() } - pts.minOf { it.y() })
            }!!
            val pts = allFaces[index]
            val xs = FloatArray(pts.size) { pts[it].x() }
            val ys = FloatArray(pts.size) { pts[it].y() }
            FaceGeometry.measure(xs, ys, w, h)?.let { measure ->
                val probabilities = faceResult.faceBlendshapes().orElse(emptyList()).getOrNull(index)
                    ?.associate { it.categoryName() to it.score() }
                    ?.let(face::probabilities)
                    .orEmpty()
                val matrix = faceResult.facialTransformationMatrixes().orElse(emptyList()).getOrNull(index)
                val (yaw, pitch, roll) = matrix?.let(FaceGeometry::pose) ?: Triple(0.0, 0.0, 0.0)
                faceReading = FaceReading(measure, probabilities, yaw, pitch, roll)
            }
        }

        val handResult = hands.detect(image)
        val handList = handResult.landmarks().mapIndexed { i, points ->
            val joints = points.map { VPoint(it.x().toDouble(), 1.0 - it.y()) }
            val classified = hand.classify(points.map { HandGestureClassifier.Point(it.x(), it.y()) }, w, h)
            var shape = classified?.first
            var probability = classified?.second ?: 0.0
            // 손가락 하트는 규칙뿐이다(iOS 와 같다). 가운뎃손가락으로 읽은 것도 하트 규칙이 맞으면 하트로 본다.
            val world = handResult.worldLandmarks().getOrNull(i)?.map { doubleArrayOf(it.x().toDouble(), it.y().toDouble(), it.z().toDouble()) }
            if ((shape == null || shape == "middle_finger") &&
                ((world != null && HandRules.fingerHeart3d(world)) || HandRules.fingerHeart(joints, w, h))
            ) {
                shape = "heart"
                probability = 1.0
            }
            // 뒤집지 않은 카메라 프레임에서 MediaPipe 의 좌우는 사람 기준과 같다.
            // (처음엔 거울상 기준이라 보고 뒤집었는데, 2026-10-14 웹캠 실측에서 반대로 나와 바로잡았다.)
            val label = handResult.handedness().getOrNull(i)?.firstOrNull()?.categoryName()
            val side = when (label) {
                "Left" -> "왼손"
                "Right" -> "오른손"
                else -> ""
            }
            val area = (joints.maxOf { it.x } - joints.minOf { it.x }) * (joints.maxOf { it.y } - joints.minOf { it.y })
            Hand(joints = joints, shape = shape, probability = probability, side = side, area = area)
        }

        if (frame % 3 == 0) lastBody = body(image)

        // SigLIP2: 얼굴 조각은 3장마다(혀), 화면 전체는 10장마다(상황·동물) — iOS 와 같은 주기.
        var tongue: Double? = null
        val encoder = siglip
        val faceNow = faceReading
        if (encoder != null && faceNow != null) {
            if (frame - faceEmbeddingFrame >= 3 || lastFaceEmbedding == null) {
                lastFaceEmbedding = SigLipEncoder.faceRect(faceNow.measure.box, w, h)?.let { encoder.embed(bitmap, it) }
                faceEmbeddingFrame = frame
            }
            val e = lastFaceEmbedding
            if (e != null && faceNow.measure.mouthInside) tongue = tongueHead?.score(e)
        } else {
            lastFaceEmbedding = null
        }
        if (encoder != null && frame % 10 == 0) {
            encoder.embed(bitmap)?.let { e ->
                lastScene = sceneTable?.words(e).orEmpty()
                lastAnimals = animalTable?.animals(e).orEmpty()
            }
        }

        return FrameReading(
            faceCount = allFaces.size,
            face = faceReading,
            hands = handList,
            brightness = brightness(bitmap),
            body = lastBody,
            width = w,
            height = h,
            tongue = tongue,
            tongueThreshold = tongueHead?.threshold ?: 0.5,
            scene = lastScene,
            animals = lastAnimals,
        )
    }

    /** 몸 관절(iOS Engine.body): 두 손목이 코보다 위면 팔을 듦, 어깨선 기울기(도). */
    private fun body(image: com.google.mediapipe.framework.image.MPImage): BodyState? {
        val pose = poses.detect(image).landmarks().firstOrNull() ?: return null
        fun pt(i: Int): VPoint? {
            val p = pose.getOrNull(i) ?: return null
            if (p.visibility().orElse(1f) < 0.3f) return null
            return VPoint(p.x().toDouble(), 1.0 - p.y())
        }
        val nose = pt(0)
        val ls = pt(11)
        val rs = pt(12)
        val lw = pt(15)
        val rw = pt(16)
        val armsUp = nose != null && lw != null && rw != null && lw.y > nose.y && rw.y > nose.y
        if (ls != null && rs != null) {
            val dx = abs(ls.x - rs.x)
            val dy = abs(ls.y - rs.y)
            return BodyState(armsUp, atan2(dy, max(dx, 1e-6)) * 180 / Math.PI)
        }
        return if (armsUp) BodyState(true, 0.0) else null
    }

    /** 평균 밝기(0~255). 32x32 격자로 표본을 뽑는다. */
    private fun brightness(bitmap: Bitmap): Double {
        val steps = 32
        var sum = 0.0
        var n = 0
        for (iy in 0 until steps) for (ix in 0 until steps) {
            val c = bitmap.getPixel(ix * (bitmap.width - 1) / (steps - 1), iy * (bitmap.height - 1) / (steps - 1))
            sum += 0.299 * ((c shr 16) and 0xff) + 0.587 * ((c shr 8) and 0xff) + 0.114 * (c and 0xff)
            n += 1
        }
        return if (n > 0) sum / n else 128.0
    }

    override fun close() {
        hands.close()
        faces.close()
        poses.close()
        siglip?.close()
    }

    private companion object {
        fun asset(context: Context, name: String) =
            context.assets.open(name).bufferedReader().use { it.readText() }
    }
}

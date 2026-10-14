package com.dokilabs.android.observation

import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.sqrt

/*
 * iOS 관찰 엔진의 규칙(ObservationTracker·HandRules)을 그대로 옮기려고 **Vision 좌표**(0~1, 아래가 0)를 쓴다.
 * MediaPipe 좌표(위가 0)는 받는 자리에서 한 번만 뒤집는다.
 */

data class VPoint(val x: Double, val y: Double)

data class VRect(val minX: Double, val minY: Double, val width: Double, val height: Double) {
    val maxX: Double get() = minX + width
    val maxY: Double get() = minY + height
    val midX: Double get() = minX + width / 2
    val midY: Double get() = minY + height / 2

    fun contains(p: VPoint) = p.x >= minX && p.x <= maxX && p.y >= minY && p.y <= maxY

    /** dx·dy 가 음수면 넓힌다(CGRect.insetBy 와 같다). */
    fun inset(dx: Double, dy: Double) = VRect(minX + dx, minY + dy, width - 2 * dx, height - 2 * dy)

    companion object {
        fun bounding(points: List<VPoint>): VRect {
            val minX = points.minOf { it.x }
            val minY = points.minOf { it.y }
            return VRect(minX, minY, points.maxOf { it.x } - minX, points.maxOf { it.y } - minY)
        }
    }
}

/** 얼굴 한 장을 잰 값(iOS `FaceMeasure`). 비율은 두 눈 사이 거리 = 1 로 맞춘 값이다. */
class FaceMeasure(
    val ratios: Map<String, Double>,
    /** 얼굴 상자(Vision 좌표). */
    val box: VRect,
    /** 두 눈과 눈썹을 덮는 영역. 손이 가리는지 볼 때 쓴다. */
    val eyesRect: VRect,
    /** 입 영역. */
    val mouthRect: VRect,
    /** 입 조각(입 너비 1.8배·눈 사이 1.2배 중 큰 정사각형)이 사진 안에 90% 이상 들어오나. 아니면 혀를 묻지 않는다(iOS 와 같다). */
    val mouthInside: Boolean = true,
)

/**
 * MediaPipe 얼굴 478점 → iOS `FaceFeatures.measure` 와 같은 정의의 비율.
 *
 * 두 눈을 이은 선이 수평이 되게 돌리고 두 눈 사이 거리가 1 이 되게 줄인 좌표(위가 0)에서 잰다.
 * iOS 는 Apple 의 76점을 쓰고 여기는 MediaPipe 의 같은 부위 점을 쓴다. 입·눈 크기의 절대 문턱 몇 개를 빼면
 * iOS 규칙은 '평소 얼굴 대비'로 판단해서 점 개수가 달라도 같은 규칙이 통한다.
 */
object FaceGeometry {
    private val EYE_1 = intArrayOf(33, 7, 163, 144, 145, 153, 154, 155, 133, 246, 161, 160, 159, 158, 157, 173)
    private val EYE_2 = intArrayOf(263, 249, 390, 373, 374, 380, 381, 382, 362, 466, 388, 387, 386, 385, 384, 398)
    private val BROW_1 = intArrayOf(46, 53, 52, 65, 55, 70, 63, 105, 66, 107)
    private val BROW_2 = intArrayOf(276, 283, 282, 295, 285, 300, 293, 334, 296, 336)
    private val OUTER_LIPS = intArrayOf(61, 146, 91, 181, 84, 17, 314, 405, 321, 375, 291, 409, 270, 269, 267, 0, 37, 39, 40, 185)
    private val INNER_LIPS = intArrayOf(78, 95, 88, 178, 87, 14, 317, 402, 318, 324, 308, 415, 310, 311, 312, 13, 82, 81, 80, 191)
    private val NOSE = intArrayOf(1, 2, 98, 327, 4, 5, 195, 197, 6, 168)
    private const val IRIS_1 = 468
    private const val IRIS_2 = 473

    /** [x]·[y] 는 MediaPipe 정규 좌표(왼쪽 위 원점). */
    fun measure(x: FloatArray, y: FloatArray, width: Int, height: Int): FaceMeasure? {
        if (x.size < 468 || y.size < 468 || width <= 0 || height <= 0) return null
        val w = width.toDouble()
        val h = height.toDouble()
        fun px(i: Int) = Pair(x[i] * w, y[i] * h)
        fun mean(ids: IntArray, f: (Int) -> Pair<Double, Double> = ::px): Pair<Double, Double> {
            var sx = 0.0
            var sy = 0.0
            ids.forEach { val p = f(it); sx += p.first; sy += p.second }
            return Pair(sx / ids.size, sy / ids.size)
        }
        val c1 = mean(EYE_1)
        val c2 = mean(EYE_2)
        // 사진에서 왼쪽에 있는 눈을 a 로 둔다(iOS 와 같다).
        val firstLeft = c1.first <= c2.first
        val eyeA = if (firstLeft) EYE_1 else EYE_2
        val eyeB = if (firstLeft) EYE_2 else EYE_1
        val browA = if (firstLeft) BROW_1 else BROW_2
        val browB = if (firstLeft) BROW_2 else BROW_1
        val a = if (firstLeft) c1 else c2
        val b = if (firstLeft) c2 else c1
        val dx = b.first - a.first
        val dy = b.second - a.second
        val iod = sqrt(dx * dx + dy * dy)
        if (iod <= 4) return null
        val cx = (a.first + b.first) / 2
        val cy = (a.second + b.second) / 2
        val cos = dx / iod
        val sin = dy / iod
        fun align(i: Int): Pair<Double, Double> {
            val (px, py) = px(i)
            val ux = px - cx
            val uy = py - cy
            return Pair((ux * cos + uy * sin) / iod, (-ux * sin + uy * cos) / iod)
        }
        fun aligned(ids: IntArray) = ids.map(::align)
        fun spanW(p: List<Pair<Double, Double>>) = p.maxOf { it.first } - p.minOf { it.first }
        fun spanH(p: List<Pair<Double, Double>>) = p.maxOf { it.second } - p.minOf { it.second }
        fun meanOf(p: List<Pair<Double, Double>>) = Pair(p.sumOf { it.first } / p.size, p.sumOf { it.second } / p.size)

        val o = aligned(OUTER_LIPS)
        val inner = aligned(INNER_LIPS)
        val eyeL = aligned(eyeA)
        val eyeR = aligned(eyeB)
        val browL = aligned(browA)
        val browR = aligned(browB)
        val left = o.minByOrNull { it.first }!!
        val right = o.maxByOrNull { it.first }!!
        val lipCenter = meanOf(o)
        val ow = max(spanW(o), 1e-6)
        val ratios = HashMap<String, Double>()
        ratios["mouthGap"] = spanH(inner) / ow
        ratios["mouthHeight"] = spanH(o) / ow
        ratios["mouthWidth"] = spanW(o)
        ratios["cornerLift"] = lipCenter.second - (left.second + right.second) / 2
        ratios["eyeOpenLeft"] = spanH(eyeL) / max(spanW(eyeL), 1e-6)
        ratios["eyeOpenRight"] = spanH(eyeR) / max(spanW(eyeR), 1e-6)
        ratios["browLeft"] = meanOf(eyeL).second - meanOf(browL).second
        ratios["browRight"] = meanOf(eyeR).second - meanOf(browR).second
        ratios["browGap"] = meanOf(browR).first - meanOf(browL).first
        ratios["noseToLip"] = lipCenter.second - meanOf(aligned(NOSE)).second
        // 시선: 눈동자가 눈 안에서 어디 있나(0 = 사진 왼쪽 끝, 1 = 오른쪽 끝). 사진 좌표로 잰다.
        if (x.size > IRIS_2) {
            fun gaze(eye: IntArray, iris: Double): Double? {
                val xs = eye.map { x[it] * w }
                val minX = xs.minOrNull()!!
                val span = xs.maxOrNull()!! - minX
                return if (span > 1) (iris - minX) / span else null
            }
            val iris1 = x[IRIS_1] * w
            val iris2 = x[IRIS_2] * w
            // 눈동자 둘을 가까운 눈에 붙인다.
            val (forA, forB) = if (abs(iris1 - a.first) <= abs(iris2 - a.first)) Pair(iris1, iris2) else Pair(iris2, iris1)
            val ga = gaze(eyeA, forA)
            val gb = gaze(eyeB, forB)
            if (ga != null && gb != null) ratios["gazeX"] = (ga + gb) / 2
        }
        fun vpoints(ids: IntArray) = ids.map { VPoint(x[it].toDouble(), 1.0 - y[it]) }
        fun area(ids: IntArray, grow: Double): VRect {
            val r = VRect.bounding(vpoints(ids))
            val g = max(r.width, r.height) * grow
            return r.inset(-g, -g)
        }
        val all = (0 until 468).map { VPoint(x[it].toDouble(), 1.0 - y[it]) }
        val lipsX = OUTER_LIPS.map { x[it] * w }
        val lipsY = OUTER_LIPS.map { y[it] * h }
        val mouthW = lipsX.maxOrNull()!! - lipsX.minOrNull()!!
        val mcx = (lipsX.maxOrNull()!! + lipsX.minOrNull()!!) / 2
        val mcy = (lipsY.maxOrNull()!! + lipsY.minOrNull()!!) / 2
        val side = max(mouthW * 1.8, iod * 1.2)
        val ix = (minOf(w, mcx + side / 2) - maxOf(0.0, mcx - side / 2)).coerceAtLeast(0.0)
        val iy = (minOf(h, mcy + side / 2) - maxOf(0.0, mcy - side / 2)).coerceAtLeast(0.0)
        return FaceMeasure(
            ratios = ratios,
            box = VRect.bounding(all),
            eyesRect = area(eyeA + eyeB + browA + browB, 0.15),
            mouthRect = area(OUTER_LIPS, 0.25),
            mouthInside = ix * iy >= side * side * 0.9,
        )
    }

    /**
     * MediaPipe 얼굴 변환 행렬(4x4) → (yaw, pitch, roll) 도.
     * pitch 는 고개를 숙이면 + (iOS 와 같은 방향). 공개 사진 259장에서 코 위치와의 상관 0.91 로 방향을 확인했다.
     * 행렬 배열의 행·열 순서는 이동 성분 자리로 가린다(열 우선이면 12~14 에 있다).
     */
    fun pose(m: FloatArray): Triple<Double, Double, Double> {
        if (m.size < 16) return Triple(0.0, 0.0, 0.0)
        val columnMajor = abs(m[14]) >= abs(m[11])
        fun r(row: Int, col: Int): Double = (if (columnMajor) m[col * 4 + row] else m[row * 4 + col]).toDouble()
        val fx = r(0, 2)
        val fy = r(1, 2)
        val fz = r(2, 2)
        val deg = 180.0 / Math.PI
        val yaw = atan2(fx, fz) * deg
        val pitch = atan2(-fy, fz) * deg
        val roll = atan2(r(1, 0), r(0, 0)) * deg
        return Triple(yaw, pitch, roll)
    }

    internal fun distance(a: VPoint, b: VPoint) = hypot(a.x - b.x, a.y - b.y)
}

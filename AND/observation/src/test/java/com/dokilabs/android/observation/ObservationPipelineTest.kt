package com.dokilabs.android.observation

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.cos
import kotlin.math.sin

class ObservationPipelineTest {
    private fun items(json: String?) = JSONObject(json!!).getJSONArray("items").let { a -> List(a.length()) { a.getJSONObject(it) } }

    private fun hand(side: String, shape: String?, cx: Double = 0.5, cy: Double = 0.5) = Hand(
        joints = List(21) { i -> VPoint(cx + (i % 5) * 0.01, cy + (i / 5) * 0.01) },
        shape = shape,
        probability = 0.95,
        side = side,
        area = 0.01,
    )

    private fun frame(t: Double, hands: List<Hand> = emptyList(), stable: Set<String> = emptySet()) =
        FrameState(time = t, face = null, faceCount = 0, hands = hands, stableShapes = stable, brightness = 120.0, width = 480, height = 640)

    @Test fun handItemCarriesSideAndPlaceAndHidesVisibleHandOfSameSide() {
        val buffer = ObservationBuffer()
        buffer.ingest(ObservationItem("hand-오른손-v_sign-얼굴 옆", 2.43, 1_000,
            detail = TrackerDetail(hand = HandDetail("v_sign", "오른손", "얼굴 옆", false))))
        buffer.ingest(ObservationItem("hand-오른손-f00000-얼굴 옆", 1.0, 1_000,
            detail = TrackerDetail(hand = HandDetail(null, "오른손", "얼굴 옆", false))))
        buffer.ingest(ObservationItem("imp-smile", 1.2, 1_200, detail = TrackerDetail(weak = true)))
        val list = items(ObservationContract.payload(cameraOn = true, drained = buffer.drainForTurn(1_500)))
        assertEquals(listOf("hand.v_sign", "face.smile"), list.map { it.getString("key") })
        assertEquals("right", list[0].getString("side"))
        assertEquals("beside_face", list[0].getString("where"))
        assertEquals(2.4, list[0].getDouble("for_s"), 1e-9)
        assertTrue(list[1].getBoolean("weak"))
    }

    @Test fun eventsHaveNoDurationAndAreSentOnce() {
        val buffer = ObservationBuffer()
        buffer.ingest(ObservationItem("nod", 0.0, 1_000, event = true))
        buffer.ingest(ObservationItem("returned", 0.0, 1_000, event = true, detail = TrackerDetail(gapSeconds = 12, count = 2)))
        val first = items(ObservationContract.payload(true, buffer.drainForTurn(1_200)))
        val byKey = first.associateBy { it.getString("key") }
        assertFalse(byKey.getValue("head.nod").has("for_s"))
        assertEquals(12, byKey.getValue("presence.returned").getInt("gap_s"))
        assertEquals(2, byKey.getValue("presence.returned").getInt("count_5m"))
        buffer.ingest(ObservationItem("nod", 0.0, 1_300, event = true))
        assertTrue(buffer.drainForTurn(1_400).isEmpty())
    }

    @Test fun cameraOffSendsNothingAndMultiplePeopleIsAlone() {
        assertNull(ObservationContract.payload(cameraOn = false, drained = emptyList()))
        val list = items(ObservationContract.payload(cameraOn = true, drained = emptyList(), multiplePeopleFor = 3.04))
        assertEquals(listOf("status.multiple_people"), list.map { it.getString("key") })
        assertEquals(3.0, list.single().getDouble("for_s"), 1e-9)
    }

    @Test fun exclusiveRulesFollowIos() {
        val picked = ObservationContract.select(listOf(
            ObservationContract.PublicItem("face.mouth_open", 0.1, 1.0),
            ObservationContract.PublicItem("face.mouth_slightly_open", 0.1, 1.0),
            ObservationContract.PublicItem("head.down", 0.5, 1.0),
            ObservationContract.PublicItem("head.up", 0.2, 1.0),
            ObservationContract.PublicItem("hands.heart", 0.1, 1.0),
            ObservationContract.PublicItem("hands.touching", 0.1, 1.0),
        )).map { it.key }
        assertEquals(listOf("hands.heart", "head.up", "face.mouth_open"), picked)
    }

    @Test fun absentThenReturned() {
        val tracker = ObservationTracker()
        var t = 0.0
        var keys = emptyList<String>()
        while (t <= 6.0) { keys = tracker.observe(frame(t)).map { it.key }; t += 0.2 }
        assertTrue("absent" in keys)
        val face = FaceState(
            FaceMeasure(emptyMap(), VRect(0.3, 0.3, 0.3, 0.3), VRect(0.3, 0.5, 0.3, 0.1), VRect(0.4, 0.35, 0.1, 0.05)),
            emptyMap(), emptySet(), 0.0, 0.0, 0.0, false, false,
        )
        val back = tracker.observe(FrameState(t, face, 1, emptyList(), emptySet(), 120.0, 480, 640))
        assertTrue(back.any { it.group == "방금" && it.key == "returned" })
        assertTrue((tracker.details.getValue("returned").gapSeconds ?: 0) >= 5)
    }

    @Test fun stableHandShapeWithoutFaceIsHandOnly() {
        val tracker = ObservationTracker()
        var out = emptyList<ObservationTracker.Observed>()
        var t = 0.0
        while (t <= 1.0) {
            out = tracker.observe(frame(t, listOf(hand("오른손", "v_sign")), setOf("v_sign")))
            t += 0.2
        }
        val key = out.single { it.group == "손" }.key
        assertEquals("hand-오른손-v_sign-얼굴 없이 손만", key)
        val detail = tracker.details.getValue(key).hand!!
        assertEquals("v_sign", detail.shape)
        // 굳지 않은 모양은 손가락 열쇠로 남는다(공개 열쇠는 hand.visible).
        val loose = ObservationTracker().observe(frame(0.0, listOf(hand("왼손", "v_sign")), emptySet()))
        assertTrue(loose.isEmpty())
    }

    @Test fun nodIsOneDownAndBackCycle() {
        val pitch = listOf(0.0, 0.0, 6.0, 14.0, 16.0, 9.0, 2.0, 0.0)
        val samples = pitch.mapIndexed { i, p -> ObservationTracker.HeadPoseSample(i * 0.15, 0.0, p) }
        assertEquals("nod", ObservationTracker.headMotion(samples))
        // 숙인 채 잠시 머물렀다 돌아오면 끄덕임이 아니다.
        val held = listOf(0.0, 0.0, 16.0, 16.0, 16.0, 16.0, 16.0, 0.0, 0.0)
            .mapIndexed { i, p -> ObservationTracker.HeadPoseSample(i * 0.15, 0.0, p) }
        assertNull(ObservationTracker.headMotion(held))
    }

    @Test fun repeatedNodsAreANod() {
        val pitch = listOf(0.0, 8.0, 1.0, 9.0, 0.0, 8.0, 1.0)
        val samples = pitch.mapIndexed { i, p -> ObservationTracker.HeadPoseSample(i * 0.2, 0.0, p) }
        assertEquals("nod", ObservationTracker.headMotion(samples))
    }

    @Test fun webcamFingerHeartIn3d() {
        // 2026-10-14 웹캠 실측 한 장(손바닥이 카메라 쪽으로 누워 2D 규칙은 놓쳤다).
        val heart = listOf(
            doubleArrayOf(-0.0047, 0.0387, 0.0822),
            doubleArrayOf(-0.0107, 0.0063, 0.0607),
            doubleArrayOf(-0.0024, -0.0166, 0.0454),
            doubleArrayOf(0.0058, -0.0456, 0.0154),
            doubleArrayOf(-0.0062, -0.0716, -0.0082),
            doubleArrayOf(-0.0162, -0.0167, 0.0011),
            doubleArrayOf(0.0017, -0.0358, -0.0040),
            doubleArrayOf(0.0200, -0.0514, 0.0105),
            doubleArrayOf(0.0328, -0.0601, 0.0296),
            doubleArrayOf(-0.0052, -0.0017, -0.0016),
            doubleArrayOf(0.0172, -0.0275, -0.0043),
            doubleArrayOf(0.0134, -0.0255, 0.0227),
            doubleArrayOf(-0.0031, -0.0181, 0.0535),
            doubleArrayOf(0.0114, 0.0108, -0.0026),
            doubleArrayOf(0.0271, -0.0129, -0.0008),
            doubleArrayOf(0.0224, -0.0113, 0.0222),
            doubleArrayOf(0.0138, -0.0001, 0.0467),
            doubleArrayOf(0.0194, 0.0267, 0.0083),
            doubleArrayOf(0.0337, 0.0079, 0.0107),
            doubleArrayOf(0.0286, 0.0041, 0.0264),
            doubleArrayOf(0.0193, 0.0104, 0.0443),
        )
        assertTrue(HandRules.fingerHeart3d(heart))
        // 다섯 손가락을 곧게 편 손은 하트가 아니다.
        val open = (0 until 21).map { i ->
            if (i == 0) doubleArrayOf(0.0, 0.0, 0.0)
            else { val f = (i - 1) / 4; val k = (i - 1) % 4 + 1; doubleArrayOf(-0.04 + f * 0.02, -0.02 * k - 0.03, 0.0) }
        }
        assertFalse(HandRules.fingerHeart3d(open))
    }

    @Test fun headDownIsPositivePitch() {
        // x 축으로 20도 숙인 회전(카메라 좌표: y 위, z 화면 밖) + 이동, 열 우선 4x4.
        val a = Math.toRadians(20.0)
        val r = arrayOf(doubleArrayOf(1.0, 0.0, 0.0), doubleArrayOf(0.0, cos(a), -sin(a)), doubleArrayOf(0.0, sin(a), cos(a)))
        val m = FloatArray(16)
        for (row in 0..2) for (col in 0..2) m[col * 4 + row] = r[row][col].toFloat()
        m[14] = -50f
        m[15] = 1f
        val (_, pitch, _) = FaceGeometry.pose(m)
        assertEquals(20.0, pitch, 0.5)
    }

    @Test fun pairFeaturesHaveIosLength() {
        val a = List(21) { VPoint(0.3 + it * 0.001, 0.5) }
        val b = List(21) { VPoint(0.6 + it * 0.001, 0.5) }
        assertEquals(110, HandPairClassifier.features(a, b, 480, 640)!!.size)
    }
}

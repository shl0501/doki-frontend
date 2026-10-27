package com.dokilabs.android.network

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class CallResumeTest {
    private fun detail(session: String?) = JSONObject("""{"call_id":7,"status":"active","mission_stage":2,"session":${session ?: "null"}}""")

    private val active = """{
        "run_status":"ACTIVE","turns_used":3,"turns_remaining":7,"turn_limit":10,
        "messages":[
            {"turn_no":0,"role":"character","text":"안녕"},
            {"turn_no":1,"role":"user","text":" 반가워 "},
            {"turn_no":1,"role":"character","text":"나도"},
            {"turn_no":2,"role":"system","text":"무시"},
            {"turn_no":2,"role":"user","text":"   "},
            {"role":"user","text":"턴 없음"}
        ],
        "affinity":{"score":42,"target":100,"last_turn_no":3,"last_turn_total":5,"top_category":null}
    }"""

    @Test fun readsTranscriptAndAffinity() {
        val session = parseCallResumeSession(detail(active))!!
        assertEquals("ACTIVE", session.runStatus)
        // 시스템 줄·빈 줄·턴 없는 줄은 버리고 앞뒤 공백은 걷는다.
        assertEquals(
            listOf(CallResumeLine(0, false, "안녕"), CallResumeLine(1, true, "반가워"), CallResumeLine(1, false, "나도")),
            session.lines,
        )
        assertEquals(AffinityUpdate(score = 42, target = 100, turnNo = 3, turnTotal = 5, topCategory = null), session.affinity)
        assertTrue(session.acceptsInput)
        assertTrue(session.resumable)
    }

    @Test fun usedTurnsFollowServerRemaining() {
        val session = parseCallResumeSession(detail(active))!!
        assertEquals(3, session.restoredUsedTurns(10))
        // 화면 한도가 서버보다 작아도 넘치지 않는다.
        assertEquals(0, session.restoredUsedTurns(5))
    }

    @Test fun closedRunFillsTurnsForConfession() {
        val s = parseCallResumeSession(detail("""{"run_status":"RESOLVING","turns_used":10,"turns_remaining":0}"""))!!
        assertFalse(s.acceptsInput)
        assertTrue(s.resumable)
        assertEquals(10, s.restoredUsedTurns(10))
    }

    @Test fun openingOnlyRunIsNotResumable() {
        val s = parseCallResumeSession(detail("""{"run_status":"ACTIVE","turns_used":0,"turns_remaining":10}"""))!!
        assertFalse(s.resumable)
        val done = parseCallResumeSession(detail("""{"run_status":"COMPLETED","turns_used":4}"""))!!
        assertFalse(done.resumable)
    }

    @Test fun malformedAffinityKeepsTranscript() {
        val s = parseCallResumeSession(detail("""{"run_status":"ACTIVE","turns_used":1,"messages":[{"turn_no":1,"role":"user","text":"hi"}],"affinity":{"score":"x","target":0}}"""))!!
        assertNull(s.affinity)
        assertEquals(1, s.lines.size)
        // turns_remaining 이 없으면 쓴 턴으로 센다.
        assertEquals(1, s.restoredUsedTurns(10))
    }

    @Test fun missingSessionIsNull() {
        assertNull(parseCallResumeSession(detail(null)))
        assertNull(parseCallResumeSession(detail("""{"turns_used":1}""")))
    }

    @Test fun openingAlreadyPlayedIsOnlyThat409() {
        // api-svc `_coded_error(409, "OPENING_ALREADY_PLAYED")` 모양 그대로.
        assertTrue(isOpeningAlreadyPlayed("""HTTP 409: {"detail":{"code":"OPENING_ALREADY_PLAYED"}}"""))
        // 같은 409 라도 다른 코드는 아니다 — 다시 시도가 맞는 경우가 섞여 있다.
        assertFalse(isOpeningAlreadyPlayed("""HTTP 409: {"detail":{"code":"CLIENT_MESSAGE_ID_REUSED"}}"""))
        // 다른 상태에 같은 코드가 실려도 아니다.
        assertFalse(isOpeningAlreadyPlayed("""HTTP 402: {"detail":{"code":"OPENING_ALREADY_PLAYED"}}"""))
        assertFalse(isOpeningAlreadyPlayed("HTTP 409: <html>bad gateway</html>"))
        assertFalse(isOpeningAlreadyPlayed("timeout"))
        assertFalse(isOpeningAlreadyPlayed(null))
    }
}

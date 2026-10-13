package com.dokilabs.android.push

import org.junit.Assert.*
import org.junit.Test
import java.time.Instant

class MorningCallPayloadTest {
    private val now = Instant.parse("2026-10-01T07:00:00Z")
    private val data = mapOf("type" to "morning_call", "occurrence_id" to "42", "character_id" to "7", "expires_at" to "2026-10-01T07:02:00+00:00")
    @Test fun validPayloadPreservesOccurrence() {
        val payload = MorningCallPayload.parse(data, now)!!
        assertEquals(42L, payload.occurrenceId)
        assertEquals("7", payload.characterId)
        assertFalse(payload.isValid(Instant.parse("2026-10-01T07:02:00Z")))
    }
    @Test fun expiredOrMalformedPayloadCannotOpenCall() {
        assertNull(MorningCallPayload.parse(data, now.plusSeconds(120)))
        for ((key, value) in listOf("type" to "other", "occurrence_id" to "0", "occurrence_id" to "99999999999999999999999", "character_id" to "-7", "expires_at" to "invalid")) {
            assertNull(MorningCallPayload.parse(data + (key to value), now))
        }
        data.keys.forEach { assertNull(MorningCallPayload.parse(data - it, now)) }
    }
    private val missed = mapOf("type" to "morning_call_missed", "occurrence_id" to "42", "character_id" to "7",
        "title" to "부재중 모닝콜 · 유나", "body" to "모닝콜을 놓쳤어요.", "scheduled_at" to "2026-10-01T07:00:00+00:00")
    @Test fun missedPayloadKeepsOccurrenceAndText() {
        val parsed = MorningCallMissed.parse(missed)!!
        assertEquals(42L, parsed.occurrenceId)
        assertEquals("7", parsed.characterId)
        assertEquals("부재중 모닝콜 · 유나", parsed.title)
        // 회차 푸시와 섞이지 않는다.
        assertNull(MorningCallPayload.parse(missed, now))
        assertNull(MorningCallMissed.parse(data))
    }
    @Test fun missedPayloadFallsBackToDefaultTextAndRejectsBadIds() {
        assertEquals("부재중 모닝콜", MorningCallMissed.parse(missed - "title")!!.title)
        assertNull(MorningCallMissed.parse(missed + ("occurrence_id" to "0")))
        assertNull(MorningCallMissed.parse(missed - "character_id"))
    }
}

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
}

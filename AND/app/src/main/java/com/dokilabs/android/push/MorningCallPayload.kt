package com.dokilabs.android.push

import java.time.Instant

data class MorningCallPayload(val occurrenceId: Long, val characterId: String, val expiresAt: Instant) {
    fun isValid(now: Instant = Instant.now()) = expiresAt.isAfter(now)

    companion object {
        fun parse(data: Map<String, String>, now: Instant = Instant.now()): MorningCallPayload? {
            if (data["type"] != "morning_call") return null
            val occurrence = data["occurrence_id"]?.toLongOrNull()?.takeIf { it > 0 } ?: return null
            val character = data["character_id"]?.toLongOrNull()?.takeIf { it > 0 } ?: return null
            val expiry = runCatching { Instant.parse(data["expires_at"]) }.getOrNull() ?: return null
            return MorningCallPayload(occurrence, character.toString(), expiry).takeIf { it.isValid(now) }
        }
    }
}

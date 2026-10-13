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

/** 받지 못하고 만료된 회차. 서버가 울렸던 기기에만 한 번 보낸다(`morning_call_missed`). */
data class MorningCallMissed(val occurrenceId: Long, val characterId: String, val title: String, val body: String) {
    companion object {
        fun parse(data: Map<String, String>): MorningCallMissed? {
            if (data["type"] != "morning_call_missed") return null
            val occurrence = data["occurrence_id"]?.toLongOrNull()?.takeIf { it > 0 } ?: return null
            val character = data["character_id"]?.toLongOrNull()?.takeIf { it > 0 } ?: return null
            return MorningCallMissed(
                occurrence, character.toString(),
                data["title"]?.takeIf { it.isNotBlank() } ?: "부재중 모닝콜",
                data["body"]?.takeIf { it.isNotBlank() } ?: "모닝콜을 놓쳤어요.",
            )
        }
    }
}

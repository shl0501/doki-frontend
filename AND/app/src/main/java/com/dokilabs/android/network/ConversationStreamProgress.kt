package com.dokilabs.android.network

import org.json.JSONObject

/** An opened connection is not proof that an answer was committed. */
data class ConversationStreamResult(
    val opened: Boolean,
    val committed: Boolean,
    val turnId: String?,
    val failureCode: String? = null,
    val fallbackAllowed: Boolean = false,
    val terminalFailure: Boolean = false,
    val reply: String? = null,
)

internal class ConversationStreamProgress {
    var committed = false
        private set
    var terminalFailure = false
        private set
    var failureCode: String? = null
        private set
    var reply = ""
        private set
    private val sentences = mutableListOf<String>()
    private val segmentIds = mutableSetOf<String>()

    fun accept(event: String, data: String): List<String> {
        return when (event) {
            "sentence" -> {
                val row = JSONObject(data)
                val text = row.optString("text").trim()
                val id = row.optString("segmentId").ifBlank { row.optString("segment_id") }
                if (committed || terminalFailure || text.isEmpty() || (id.isNotBlank() && !segmentIds.add(id))) emptyList()
                else { sentences += text; listOf(text) }
            }
            "output_ready" -> {
                if (committed || terminalFailure) return emptyList()
                val rows = JSONObject(data).optJSONArray("segments")
                val full = rows?.let { (0 until it.length()).mapNotNull { index ->
                    it.optJSONObject(index)?.optString("text")?.trim()?.takeIf(String::isNotEmpty)
                }.joinToString(" ") }.orEmpty()
                reply = full.ifBlank { sentences.joinToString(" ") }
                committed = true
                failureCode = null
                if (sentences.isEmpty() && reply.isNotBlank()) listOf(reply) else emptyList()
            }
            "failed" -> {
                if (!committed) {
                    val row = JSONObject(data)
                    failureCode = row.optString("errorCode").ifBlank { "TURN_FAILED" }
                    // failed ends this generation attempt. retryable describes a new attempt,
                    // not a still-running answer that an events GET can restart.
                    terminalFailure = true
                }
                emptyList()
            }
            else -> emptyList()
        }
    }

    fun result(opened: Boolean, turnId: String?, fallbackAllowed: Boolean = false) = ConversationStreamResult(
        opened = opened, committed = committed, turnId = turnId,
        failureCode = if (committed) null else failureCode ?: "INCOMPLETE_RESPONSE",
        fallbackAllowed = fallbackAllowed, terminalFailure = terminalFailure,
        reply = reply.takeIf { committed && it.isNotBlank() },
    )
}

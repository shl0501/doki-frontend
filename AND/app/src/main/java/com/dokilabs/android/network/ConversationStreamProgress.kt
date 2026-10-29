package com.dokilabs.android.network

import org.json.JSONObject

/** An opened connection is not proof that an answer was committed. */
data class ConversationStreamResult(
    val opened: Boolean,
    val committed: Boolean,
    val turnId: String?,
    val failureCode: String? = null,
    val terminalFailure: Boolean = false,
    val reply: String? = null,
    /** 확정된 대답의 턴 번호(output_ready `turnNo`). 호감도가 이 턴까지 반영됐는지 볼 때 쓴다. */
    val turnNo: Int? = null,
    /** 스트림을 열기 전에 서버가 크레딧 부족(402 `INSUFFICIENT_CREDIT`)으로 막았다. 턴은 접수되지 않았다. */
    val creditShort: Boolean = false,
    /** [creditShort] 일 때 서버가 알려 준 필요량·잔액. */
    val creditShortfall: CreditShortfall? = null,
)

/** 화면이 할 일 하나. 문장 말풍선, 초안 조각, 초안 버리기. */
sealed interface ConversationStreamUpdate {
    data class Sentence(val text: String) : ConversationStreamUpdate
    data class DraftDelta(val text: String) : ConversationStreamUpdate
    data object DraftReset : ConversationStreamUpdate
}

/**
 * @param useDrafts 부르는 쪽이 `draft_delta`·`draft_reset` 을 그리는가(통화 자막). 그리면
 *   초안이 한 조각이라도 온 뒤의 `sentence` 는 버린다 — 같은 글이 초안으로 이미 흐르고
 *   있어서, 둘 다 그리면 두 번 나온다(chat-svc 계약: 초안을 보였으면 sentence 는 무시).
 *   안 그리면(채팅방) 예전처럼 sentence 만 쓴다.
 */
internal class ConversationStreamProgress(private val useDrafts: Boolean = false) {
    var committed = false
        private set
    var terminalFailure = false
        private set
    var failureCode: String? = null
        private set
    var reply = ""
        private set
    var turnNo: Int? = null
        private set
    private val sentences = mutableListOf<String>()
    private val segmentIds = mutableSetOf<String>()

    /** 이번 시도에서 초안을 한 조각이라도 넘겼다. 이후 sentence 는 버린다. */
    private var draftSeen = false
    private var draftId: String? = null
    private var nextSeq = 0
    /** 순서가 깨진 초안. 더는 이어 그리지 않고 정본(output_ready)을 기다린다(웹 `draftUnusable`). */
    private var draftUnusable = false
    private var draftShowing = false

    /** 예전 창구. 문장 말풍선만 돌려준다(채팅방·테스트). */
    fun accept(event: String, data: String): List<String> =
        acceptUpdates(event, data).mapNotNull { (it as? ConversationStreamUpdate.Sentence)?.text }

    fun acceptUpdates(event: String, data: String): List<ConversationStreamUpdate> {
        return when (event) {
            "draft_delta" -> if (!useDrafts) emptyList() else reduceDraft(JSONObject(data))
            "draft_reset" -> if (!useDrafts) emptyList() else clearDraft()
            "sentence" -> {
                val row = JSONObject(data)
                val text = row.optString("text").trim()
                val id = row.optString("segmentId").ifBlank { row.optString("segment_id") }
                if (committed || terminalFailure || text.isEmpty() || (id.isNotBlank() && !segmentIds.add(id))) emptyList()
                else {
                    sentences += text
                    if (draftSeen) emptyList() else listOf(ConversationStreamUpdate.Sentence(text))
                }
            }
            "output_ready" -> {
                if (committed || terminalFailure) return emptyList()
                val row = JSONObject(data)
                val rows = row.optJSONArray("segments")
                val full = rows?.let { (0 until it.length()).mapNotNull { index ->
                    it.optJSONObject(index)?.optString("text")?.trim()?.takeIf(String::isNotEmpty)
                }.joinToString(" ") }.orEmpty()
                reply = full.ifBlank { sentences.joinToString(" ") }
                committed = true
                turnNo = row.optInt("turnNo", -1).takeIf { it >= 0 }
                failureCode = null
                // 성공한 초안은 지우지 않는다 — 화면 페이서가 남은 글자를 다 흘린 뒤 정본과 맞춘다.
                draftShowing = false
                if (sentences.isEmpty() && !draftSeen && reply.isNotBlank()) listOf(ConversationStreamUpdate.Sentence(reply)) else emptyList()
            }
            "failed" -> {
                if (!committed) {
                    val row = JSONObject(data)
                    failureCode = row.optString("errorCode").ifBlank { "TURN_FAILED" }
                    // failed ends this generation attempt. retryable describes a new attempt,
                    // not a still-running answer that an events GET can restart.
                    terminalFailure = true
                    return clearDraft()
                }
                emptyList()
            }
            else -> emptyList()
        }
    }

    /**
     * 초안 조각 하나. 웹 `ConversationTurnState.reduceDraft` 와 같은 규칙이다 — 같은 seq 가
     * 다시 오면(이어받기 GET 이 앞 이벤트를 또 줄 때) 버리고, 건너뛰거나 다른 초안이 끼면
     * 지금까지 그린 초안을 지우고 정본을 기다린다. 글자가 빠진 채 흐르는 것보다 낫다.
     */
    private fun reduceDraft(row: JSONObject): List<ConversationStreamUpdate> {
        if (committed || terminalFailure || draftUnusable) return emptyList()
        val id = row.optString("draftId")
        val seq = row.optInt("seq", -1)
        val text = row.optString("text")
        if (id.isBlank() || seq < 0 || text.isEmpty()) return markUnusable()
        val current = draftId
        if (current != null && current != id) return markUnusable()
        if (current == null && seq != 0) return markUnusable()
        if (current != null && seq < nextSeq) return emptyList()
        if (current != null && seq > nextSeq) return markUnusable()
        draftId = id
        nextSeq = seq + 1
        draftSeen = true
        draftShowing = true
        return listOf(ConversationStreamUpdate.DraftDelta(text))
    }

    private fun markUnusable(): List<ConversationStreamUpdate> {
        draftUnusable = true
        // 초안을 못 믿게 됐으면 sentence 로 돌아가지 않는다 — 앞부분이 이미 초안으로 그려졌을
        // 수 있다. 정본이 오면 처음부터 다시 흘린다.
        draftSeen = true
        return clearDraft()
    }

    private fun clearDraft(): List<ConversationStreamUpdate> {
        val had = draftShowing || draftId != null
        draftId = null
        nextSeq = 0
        draftShowing = false
        return if (had) listOf(ConversationStreamUpdate.DraftReset) else emptyList()
    }

    fun result(opened: Boolean, turnId: String?) = ConversationStreamResult(
        opened = opened, committed = committed, turnId = turnId,
        failureCode = if (committed) null else failureCode ?: "INCOMPLETE_RESPONSE",
        terminalFailure = terminalFailure,
        reply = reply.takeIf { committed && it.isNotBlank() },
        turnNo = turnNo.takeIf { committed },
    )
}

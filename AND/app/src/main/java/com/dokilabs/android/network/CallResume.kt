package com.dokilabs.android.network

import org.json.JSONObject

/*
 * 이어하기 — 나갔다 돌아온 판(웹 `VideoCallPage.restoreCall`·`CallStagePickerPage` 와 같다).
 *
 * 미션 통화는 화면을 나가도 판을 닫지 않는다(`POST /calls/{id}/leave`). 다음 `start` 가 같은
 * call_id·같은 run 으로 돌아오고 `resumed: true` 를 준다. 그때는 첫 마디를 다시 요청하지 않고
 * (서버가 409 로 막는다) `GET /calls/{id}` 의 전사·남은 턴·호감도로 화면을 되살린다.
 *
 * 화면이 없는 순수 해석이라 따로 둔다 — 단위 시험으로 모양을 묶는다.
 */

/** 지난 판의 대사 한 줄. turn 0 은 캐릭터 첫 마디다. */
data class CallResumeLine(val turnNo: Int, val fromMe: Boolean, val text: String)

/** `GET /calls/{id}` 의 `session`. run 이 없거나 chat-svc 를 못 읽으면 서버가 null 을 준다. */
data class CallResumeSession(
    /** chat-svc 원문. ACTIVE | RESOLVING | COMPLETED | ABANDONED */
    val runStatus: String,
    val turnsUsed: Int?,
    /** 0 이면 발화는 못 받고 고백(정산)만 남았다. */
    val turnsRemaining: Int?,
    val turnLimit: Int?,
    val lines: List<CallResumeLine>,
    /** 이 판의 호감도. 없으면 다음 평가가 올 때까지 비워 둔다. */
    val affinity: AffinityUpdate?,
) {
    /** 더 말할 수 있는 판인가. 아니면 입력을 닫고 고백만 남긴다. */
    val acceptsInput: Boolean get() = runStatus == "ACTIVE" && turnsRemaining != 0

    /**
     * 단계 화면이 "이어서 하기"를 띄울 판인가. 서버가 `resumed` 를 주는 조건과 같다 — 내 발화가
     * 한 번이라도 있고 run 이 살아 있다. 첫 마디만 듣고 나간 판은 새로 시작하는 것과 같다.
     */
    val resumable: Boolean get() = (turnsUsed ?: 0) > 0 && runStatus in setOf("ACTIVE", "RESOLVING")

    /**
     * 화면의 `usedTurns` 로 쓸 값. 한도는 화면이 쥔 값(`maxTurns`)이라 남은 턴을 거기서 뺀다 —
     * 그래야 "N턴 남음"이 서버와 맞는다. 더 받을 수 없는 판이면 한도를 꽉 채워 고백으로 넘긴다.
     */
    fun restoredUsedTurns(maxTurns: Int): Int {
        if (!acceptsInput) return maxTurns
        val remaining = turnsRemaining
        if (remaining != null) return (maxTurns - remaining).coerceIn(0, maxTurns)
        return (turnsUsed ?: lines.count { it.fromMe }).coerceIn(0, maxTurns)
    }
}

/** 단계 화면에서 이어서 할 수 있는 열린 판. [stage] 는 그 통화가 도전 중인 단계(mission_stage). */
data class ResumableCall(val callId: Int, val stage: Int?, val turnsRemaining: Int?)

/** `GET /calls/{id}` 본문에서 session 을 읽는다. 없거나 모양이 어긋나면 null. */
/** 이미 대화가 오간 run 에 첫 마디를 청했다 — `opening:stream` 의 409. */
internal const val OPENING_ALREADY_PLAYED_CODE = "OPENING_ALREADY_PLAYED"

/**
 * 실패 메시지(`IOException("HTTP 409: <본문>")`)가 [OPENING_ALREADY_PLAYED_CODE] 인가.
 *
 * 새 통화로 열었는데 서버가 사용자 발화가 쌓인 열린 run 을 물려준 경우다(`resumed` 없이).
 * 화면은 빈 채로 두지 말고 `GET /calls/{id}` 전사로 되살려야 한다(웹 `onOpeningAlreadyPlayed`).
 */
internal fun isOpeningAlreadyPlayed(message: String?): Boolean {
    val text = message ?: return false
    val match = Regex("""^HTTP (\d+):\s*(.*)$""", RegexOption.DOT_MATCHES_ALL).find(text.trim()) ?: return false
    if (match.groupValues[1] != "409") return false
    val detail = runCatching { JSONObject(match.groupValues[2]).optJSONObject("detail") }.getOrNull() ?: return false
    return detail.optString("code") == OPENING_ALREADY_PLAYED_CODE
}

internal fun parseCallResumeSession(detail: JSONObject): CallResumeSession? {
    val session = detail.optJSONObject("session") ?: return null
    val status = session.optString("run_status").takeIf { it.isNotBlank() } ?: return null
    val rows = session.optJSONArray("messages")
    val lines = buildList {
        if (rows != null) for (i in 0 until rows.length()) {
            val row = rows.optJSONObject(i) ?: continue
            val role = row.optString("role")
            val text = row.optString("text").trim()
            if (role != "user" && role != "character") continue
            if (text.isEmpty() || !row.has("turn_no")) continue
            add(CallResumeLine(row.optInt("turn_no"), fromMe = role == "user", text = text))
        }
    }
    return CallResumeSession(
        runStatus = status,
        turnsUsed = session.intOrNull("turns_used"),
        turnsRemaining = session.intOrNull("turns_remaining"),
        turnLimit = session.intOrNull("turn_limit"),
        lines = lines,
        affinity = session.optJSONObject("affinity")?.let(::parseResumeAffinity),
    )
}

/** 스냅샷 호감도를 턴 스트림이 주는 모양([AffinityUpdate])으로 옮긴다. */
private fun parseResumeAffinity(block: JSONObject): AffinityUpdate? {
    val score = block.intOrNull("score") ?: return null
    val target = block.intOrNull("target")?.takeIf { it > 0 } ?: return null
    return AffinityUpdate(
        score = score,
        target = target,
        turnNo = block.intOrNull("last_turn_no") ?: 0,
        turnTotal = block.intOrNull("last_turn_total"),
        topCategory = block.optString("top_category").takeIf { !block.isNull("top_category") && it.isNotBlank() },
    )
}

private fun JSONObject.intOrNull(key: String): Int? =
    if (!has(key) || isNull(key)) null else (opt(key) as? Number)?.toInt()

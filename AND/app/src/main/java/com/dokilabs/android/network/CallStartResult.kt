package com.dokilabs.android.network

import org.json.JSONObject

/**
 * 통화 한 판을 연 결과. iOS `CallSessionAPI.start` 가 던지는 경우와 같은 셋이다.
 *
 * 게스트 한도를 다른 실패와 나누는 이유는 할 일이 다르기 때문이다 — 망 오류는 다시 시도하면
 * 되지만, 한도는 몇 번을 눌러도 같은 벽이다. 섞으면 "다시 시도"만 계속 누르게 된다.
 */
sealed interface CallStartResult {
    /** [resumed] — 나갔던 판으로 돌아왔다(서버 `resumed`). 첫 마디를 다시 청하지 않고 전사로 되살린다. */
    data class Started(val callId: Int, val resumed: Boolean = false) : CallStartResult
    /** 게스트가 체험 통화를 다 썼다. [limit] 은 서버가 알려 준 횟수. */
    data class GuestLimit(val limit: Int) : CallStartResult
    data object Failed : CallStartResult
}

/** 서버가 게스트 통화 한도에 걸었을 때 주는 코드. iOS `CallSessionAPI.post` 와 같은 값이다. */
internal const val GUEST_CALL_LIMIT_CODE = "GUEST_CALL_LIMIT_REACHED"

/**
 * 실패 메시지에서 게스트 통화 한도를 읽는다. 아니면 null.
 *
 * [DokiApiClient] 는 실패를 `IOException("HTTP 403: <본문>")` 으로 던진다. 다른 창구는
 * 본문에 코드 문자열이 들어 있는지만 보지만(`"INSUFFICIENT_CREDIT" in raw`), 여기서는
 * 한도 횟수도 읽어야 해서 본문을 JSON 으로 푼다. 서버 모양은 FastAPI 의
 * `{"detail": {"code": "GUEST_CALL_LIMIT_REACHED", "limit": 3}}` 다. 횟수가 빠졌으면 3
 * (iOS 기본값과 같다).
 */
internal fun guestCallLimitFrom(message: String?): Int? {
    val text = message ?: return null
    val match = Regex("""^HTTP (\d+):\s*(.*)$""", RegexOption.DOT_MATCHES_ALL).find(text.trim()) ?: return null
    if (match.groupValues[1] != "403") return null
    val detail = runCatching { JSONObject(match.groupValues[2]).optJSONObject("detail") }.getOrNull() ?: return null
    if (detail.optString("code") != GUEST_CALL_LIMIT_CODE) return null
    return detail.optInt("limit", 3).takeIf { it > 0 } ?: 3
}

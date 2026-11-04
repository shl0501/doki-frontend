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
    data class Started(
        val callId: Int,
        val resumed: Boolean = false,
        /** 여자친구 통화의 분당 과금(서버 `billing`). 미션 통화·구버전 서버는 null. */
        val billing: CallBilling? = null,
    ) : CallStartResult
    /** 게스트가 체험 통화를 다 썼다. [limit] 은 서버가 알려 준 횟수. */
    data class GuestLimit(val limit: Int) : CallStartResult
    /**
     * 이 캐릭터에게 계정 언어([locale])의 목소리가 없다(서버 409 `VOICE_LANGUAGE_NOT_AVAILABLE`).
     * 다시 시도해도 같다 — [available] 중 하나로 언어를 바꿔야 통화가 열린다.
     */
    data class VoiceLanguageUnavailable(val locale: String, val available: List<String>) : CallStartResult
    /**
     * 크레딧이 모자라 통화를 열지 못했다(서버 402 `INSUFFICIENT_CREDIT`). 새 통화는 만들어지지 않았다.
     * 다시 시도해도 같다 — 충전해야 열린다.
     */
    data class CreditShort(val shortfall: CreditShortfall) : CallStartResult
    /**
     * 본인인증 잠금으로 막혔다(서버 403 `IDENTITY_VERIFICATION_REQUIRED`·`ADULT_REQUIRED` 등).
     * [reason] 은 `lock_reason` 값이다. 다시 시도로는 안 풀린다 — 인증 안내 시트를 띄운다.
     */
    data class Locked(val reason: String) : CallStartResult
    data class CreditConsent(val perMinute: Int) : CallStartResult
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

/** 서버가 캐릭터에 그 언어 목소리가 없을 때 주는 코드(api-svc `voice_lookup.ERROR_CODE`). */
internal const val VOICE_LANGUAGE_CODE = "VOICE_LANGUAGE_NOT_AVAILABLE"

/**
 * 실패 메시지에서 "이 언어로는 통화 불가"를 읽는다. 아니면 null.
 * 서버 모양: `{"detail": {"code": "VOICE_LANGUAGE_NOT_AVAILABLE", "locale": "hi", "available": ["ko"]}}`.
 */
internal fun voiceLanguageUnavailableFrom(message: String?): CallStartResult.VoiceLanguageUnavailable? {
    val text = message ?: return null
    val match = Regex("""^HTTP (\d+):\s*(.*)$""", RegexOption.DOT_MATCHES_ALL).find(text.trim()) ?: return null
    if (match.groupValues[1] != "409") return null
    val detail = runCatching { JSONObject(match.groupValues[2]).optJSONObject("detail") }.getOrNull() ?: return null
    if (detail.optString("code") != VOICE_LANGUAGE_CODE) return null
    val available = detail.optJSONArray("available")?.let { list ->
        (0 until list.length()).mapNotNull { list.optString(it).takeIf(String::isNotBlank) }
    }.orEmpty()
    return CallStartResult.VoiceLanguageUnavailable(detail.optString("locale"), available)
}

/**
 * 연결 화면에 들어가기 전에 언어로 막을지(2026-10-29, 웹 `callLanguageBlockOf` 와 같은 규칙).
 *
 * 캐릭터 상세의 `call_locales` 에 지금 앱 언어의 콘텐츠 코드가 없으면 서버가 통화 시작을 409 로
 * 거절한다. 회선을 연 뒤에 그걸 받으면 통화 화면에 갇히므로, 같은 안내를 미리 띄운다.
 * 목록이 없으면(구버전 서버·언어로 막지 않는 캐릭터) null. 빈 목록은 어느 언어로도 못 건다.
 *
 * @param appLocale 앱 언어 코드(`es-ES` 등). 앞 두 글자가 콘텐츠 코드다(`contentLocaleFor` 와 같다).
 */
internal fun callLanguageBlockOf(callLocales: List<String>?, appLocale: String): CallStartResult.VoiceLanguageUnavailable? {
    val list = callLocales ?: return null
    // 서버 목록은 콘텐츠 코드다. 앞 두 글자로 자르면 광둥어(zh-HK → yue)가 "zh" 가 되어 늘 막힌다.
    val wanted = com.dokilabs.android.data.contentLocaleFor(appLocale) ?: appLocale.take(2).lowercase()
    val available = list.map(String::trim).filter(String::isNotEmpty)
    return if (wanted in available) null else CallStartResult.VoiceLanguageUnavailable(wanted, available)
}

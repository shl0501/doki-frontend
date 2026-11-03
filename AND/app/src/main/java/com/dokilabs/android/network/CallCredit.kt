package com.dokilabs.android.network

import org.json.JSONObject

/*
 * 통화 크레딧 규칙(2026-10-21 서버·클라이언트 공통 계약).
 *
 * - 스테이지 도전(새 통화)마다 `price.call_credit_cost` 를 서버가 받는다. 모자라면 통화 시작이 402.
 * - 여자친구 통화는 1분마다 `price.girlfriend_call_per_minute` 를 받는다. 앱은 이용권이 끝나기
 *   5초 전에 `POST /calls/{id}/tick` 으로 다음 1분을 산다. 턴·오프닝·reaction 도 이용권이
 *   끝났으면 서버가 그 자리에서 산다 — 모자라면 셋 다 402 `INSUFFICIENT_CREDIT`.
 *
 * 여기는 서버 응답을 읽고 다음 tick 을 언제 할지 정하는 순수 함수만 둔다(JVM 단위 테스트로 돈다).
 */

/** 서버가 크레딧이 모자랄 때 주는 코드(402). */
internal const val INSUFFICIENT_CREDIT_CODE = "INSUFFICIENT_CREDIT"

/** 크레딧 부족. 서버가 알려 준 필요량·잔액. 구버전 서버는 빼고 줄 수 있어 null 을 허용한다. */
data class CreditShortfall(val required: Int?, val available: Int?)

/**
 * 실패 메시지(`IOException("HTTP 402: <본문>")`)에서 크레딧 부족을 읽는다. 아니면 null.
 * 서버 모양: `{"detail": {"code": "INSUFFICIENT_CREDIT", "message": ..., "required": 30, "available": 10}}`.
 */
internal fun insufficientCreditFrom(message: String?): CreditShortfall? {
    val text = message ?: return null
    val match = Regex("""^HTTP (\d+):\s*(.*)$""", RegexOption.DOT_MATCHES_ALL).find(text.trim()) ?: return null
    if (match.groupValues[1] != "402") return null
    val detail = runCatching { JSONObject(match.groupValues[2]).optJSONObject("detail") }.getOrNull() ?: return null
    if (detail.optString("code") != INSUFFICIENT_CREDIT_CODE) return null
    fun count(key: String): Int? =
        if (detail.has(key) && !detail.isNull(key)) detail.optInt(key, -1).takeIf { it >= 0 } else null
    return CreditShortfall(required = count("required"), available = count("available"))
}

/** 무료분 이후 가격에 대한 명시적 동의 요청만 분리한다. */
internal fun callCreditConsentFrom(message: String?): Int? {
    val match = Regex("""^HTTP (\d+):\s*(.*)$""", RegexOption.DOT_MATCHES_ALL).find(message?.trim() ?: return null) ?: return null
    val detail = runCatching { JSONObject(match.groupValues[2]).optJSONObject("detail") }.getOrNull() ?: return null
    val expected = when (detail.optString("code")) {
        "CALL_CREDIT_CONSENT_REQUIRED" -> "402"
        "PRICE_CHANGED" -> "409"
        else -> return null
    }
    if (match.groupValues[1] != expected) return null
    return detail.optInt("per_minute", 0).takeIf { it > 0 }
}

/**
 * 여자친구 통화의 분당 과금 상태(통화 시작 응답의 `billing`, tick 응답).
 * [perMinute] 가 0 이면 과금하지 않는 통화다 — tick 을 걸지 않는다.
 */
data class CallBilling(
    val perMinute: Int,
    /** 이 시각(epoch ms)까지는 이미 냈다. null 이면 과금 없음. */
    val billedUntilMs: Long?,
    val billedMinutes: Int,
    val creditBalance: Int? = null,
    val fundingSource: String = "credits",
    val allowanceRemainingSeconds: Int = 0,
) {
    val active: Boolean get() = perMinute > 0 && billedUntilMs != null

    companion object {
        /** `billing` 객체(또는 tick 응답 본문). null·모양이 틀리면 null. */
        fun parse(row: JSONObject?): CallBilling? {
            row ?: return null
            val until = if (row.isNull("billed_until")) null else parseIsoMillis(row.optString("billed_until"))
            return CallBilling(
                fundingSource = row.optString("funding_source", "credits"),
                allowanceRemainingSeconds = row.optInt("allowance_remaining_seconds", 0).coerceAtLeast(0),
                perMinute = row.optInt("per_minute", 0).coerceAtLeast(0),
                billedUntilMs = until,
                billedMinutes = row.optInt("billed_minutes", 0),
                creditBalance = if (row.has("credit_balance") && !row.isNull("credit_balance")) row.optInt("credit_balance") else null,
            )
        }

        /** ISO8601(`2026-10-21T12:00:00+00:00`·`...Z`·소수 초). 못 읽으면 null. */
        fun parseIsoMillis(raw: String?): Long? {
            val text = raw?.trim()?.takeIf { it.isNotEmpty() && it != "null" } ?: return null
            return runCatching { java.time.OffsetDateTime.parse(text).toInstant().toEpochMilli() }.getOrNull()
                ?: runCatching { java.time.Instant.parse(text).toEpochMilli() }.getOrNull()
                // 시간대가 빠진 값은 서버 관례대로 UTC 로 읽는다.
                ?: runCatching { java.time.LocalDateTime.parse(text).toInstant(java.time.ZoneOffset.UTC).toEpochMilli() }.getOrNull()
        }
    }
}

/** `POST /calls/{id}/tick` 결과. */
sealed interface CallTickResult {
    data class Ok(val billing: CallBilling) : CallTickResult
    data class CreditShort(val shortfall: CreditShortfall) : CallTickResult
    data class CreditConsent(val perMinute: Int) : CallTickResult
    data object Failed : CallTickResult
}

/** tick 일정. 계약: 이용권이 끝나기 5초 전에 사고, 실패하면 15초마다 다시 한다. */
internal object CallTickSchedule {
    const val LEAD_MS = 5_000L
    const val RETRY_MS = 15_000L
    /**
     * 연달아 부르는 최소 간격. 기기 시계가 서버보다 빠르면 "5초 전"이 이미 지난 시각으로 보여
     * 0초 간격으로 계속 부르게 된다 — 서버는 이용권이 남았으면 차감 없이 같은 값을 주므로
     * 돈은 안 나가지만 요청이 쏟아진다. 그래서 바닥을 둔다.
     */
    const val MIN_GAP_MS = 5_000L

    /** 다음 tick 까지 기다릴 시간. 과금 없는 통화면 null(걸지 않는다). */
    fun delayMs(billing: CallBilling?, nowMs: Long): Long? {
        if (billing == null || !billing.active) return null
        val until = billing.billedUntilMs ?: return null
        return (until - LEAD_MS - nowMs).coerceAtLeast(MIN_GAP_MS)
    }
}

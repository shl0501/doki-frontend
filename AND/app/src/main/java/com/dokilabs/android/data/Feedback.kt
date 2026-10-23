package com.dokilabs.android.data

import org.json.JSONObject

/*
 * 앱 안 피드백 보상(2026-10-23, api-svc 마이그레이션 151).
 *
 * 스테이지를 클리어하면 별점(1~5)과 한 줄 의견을 묻고, 처음 낸 회원에게 한 번 무상 크레딧을 준다.
 * **스토어 리뷰와 엮지 않는다** — 스토어 별점·리뷰에 보상을 거는 건 Google Play 정책 위반이다.
 * 보상은 이 피드백에 대해 이미 준 것이고, 그 뒤 높은 별점([asksStoreReview])에게만 Play 공식
 * 리뷰 창을 따로 띄운다.
 *
 * 묻는 횟수(2026-10-24, 마이그레이션 152): 창을 닫으면 서버에 알리고(`/feedback/dismiss`), 서버가
 * 며칠 뒤 다시·최대 세 번까지만 [FeedbackStatus.ask] 를 true 로 준다. 냈으면 끝.
 */

/** `GET /api/v1/members/me/feedback`. 묻는 건 [shouldAsk] 일 때만. */
data class FeedbackStatus(
    val enabled: Boolean,
    val reward: Int,
    val submitted: Boolean,
    /** 서버가 정한 "지금 물어도 되나". 152 전 서버는 안 주므로 null 이면 예전 규칙. */
    val ask: Boolean? = null,
) {
    val shouldAsk: Boolean get() = ask ?: (enabled && !submitted)

    companion object {
        fun parse(body: String?): FeedbackStatus? {
            val row = body?.let { runCatching { JSONObject(it) }.getOrNull() } ?: return null
            if (!row.has("enabled")) return null
            return FeedbackStatus(
                enabled = row.optBoolean("enabled", false),
                reward = row.optInt("reward", 0).coerceAtLeast(0),
                submitted = row.optBoolean("submitted", false),
                ask = if (row.has("ask") && !row.isNull("ask")) row.optBoolean("ask") else null,
            )
        }
    }
}

/** `POST /api/v1/members/me/feedback`. 이미 냈으면 [already] true·[granted] 0. */
data class FeedbackClaim(val granted: Int, val already: Boolean, val creditBalance: Int?) {
    companion object {
        fun parse(body: String?): FeedbackClaim? {
            val row = body?.let { runCatching { JSONObject(it) }.getOrNull() } ?: return null
            if (!row.has("granted") && !row.has("already")) return null
            return FeedbackClaim(
                granted = row.optInt("granted", 0).coerceAtLeast(0),
                already = row.optBoolean("already", false),
                creditBalance = if (row.has("credit_balance") && !row.isNull("credit_balance")) row.optInt("credit_balance") else null,
            )
        }

        fun body(rating: Int, comment: String, locale: String): String = JSONObject()
            .put("rating", rating.coerceIn(1, 5))
            .put("comment", comment.trim().take(1000).ifEmpty { JSONObject.NULL })
            .put("platform", "android")
            .put("locale", locale)
            .toString()

        /** 이 별점 이상이면 피드백을 보낸 뒤 Play 공식 리뷰 창을 띄운다(보상과 무관). */
        const val STORE_REVIEW_MIN_RATING = 4
        fun asksStoreReview(rating: Int): Boolean = rating >= STORE_REVIEW_MIN_RATING
    }
}

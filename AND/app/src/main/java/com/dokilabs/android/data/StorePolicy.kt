package com.dokilabs.android.data

import com.dokilabs.android.ui.DokiConfig

/**
 * Google Play 심사 기준으로 안드로이드에서 보여도 되는 것.
 *
 * - Play 결제(Play Billing)가 없으므로 디지털 상품을 팔거나 값을 매기지 않는다 —
 *   아직 안 산 유료 숏츠·게시물·특별행동·채팅 사진은 목록에서 아예 뺀다.
 * - 성인(ADULT·19+) 콘텐츠와 그 흔적(플랫폼 제한·성인 인증 잠금)은 띄우지 않는다.
 *
 * 서버도 같은 것을 거르지만, 구버전 서버·캐시된 응답에서도 새지 않게 앱에서 한 번 더 거른다.
 * 순수 함수라 JVM 단위 테스트에서 그대로 돈다.
 */
object StorePolicy {
    /** 디지털 상품 판매·가격 표시. Play 결제를 붙이는 날 [DokiConfig.PAYMENTS_ENABLED] 와 함께 켠다. */
    val sellsDigitalGoods: Boolean get() = DokiConfig.PAYMENTS_ENABLED

    /** 성인 콘텐츠. 안드로이드(Play) 빌드에서는 늘 꺼 둔다. */
    const val ADULT_CONTENT_ENABLED = false

    /** 성인·플랫폼 제한 잠금 사유. 이 사유로 잠긴 항목은 흔적도 남기지 않는다. */
    private val adultLockReasons = setOf("platform_restricted", "adult_required", "identity_required", "identity_verification_required")

    private fun isAdult(rating: String?) = rating.equals("ADULT", ignoreCase = true)

    fun allows(short: ShortItem, sells: Boolean = sellsDigitalGoods, adult: Boolean = ADULT_CONTENT_ENABLED): Boolean =
        (adult || !isAdult(short.audienceRating)) && (sells || short.paidOffer == null && !(short.paid.isPaid && short.paid.locked))

    fun allows(post: DokiPost, sells: Boolean = sellsDigitalGoods, adult: Boolean = ADULT_CONTENT_ENABLED): Boolean =
        (adult || !isAdult(post.audienceRating)) && (sells || post.paidOffer == null && !(post.paid.isPaid && post.paid.locked))

    fun allows(action: CallActionItem, sells: Boolean = sellsDigitalGoods, adult: Boolean = ADULT_CONTENT_ENABLED): Boolean {
        val reason = action.lockReason?.lowercase()
        if (!adult && (isAdult(action.audienceRating) || reason in adultLockReasons)) return false
        // 아직 안 산 유료 특별행동: 살 길이 없으니 시트에 올리지 않는다.
        if (!sells && !action.owned && (reason == "purchase_required" || (action.locked && (action.creditPrice ?: 0) > 0))) return false
        return true
    }

    /** 잠긴 채팅 사진(크레딧으로 여는 것)은 판매할 수 없으니 대화에서 뺀다. */
    fun allows(message: ChatMessage, sells: Boolean = sellsDigitalGoods): Boolean =
        sells || message.photo?.locked != true
}

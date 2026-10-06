package com.dokilabs.android.data

import com.dokilabs.android.ui.DokiConfig

/**
 * Google Play 심사 기준으로 안드로이드에서 보여도 되는 것.
 *
 * - 디지털 상품(크레딧으로 사는 유료 숏츠·게시물·특별행동·채팅 사진)을 팔고 값을 매길지는
 *   서버 설정 `android.store.sells_digital_goods` 가 정한다. 꺼져 있으면(기본) 아직 안 산
 *   유료 항목은 목록에서 아예 빼고, 가격·구매 창·잔액도 띄우지 않는다.
 * - 성인(ADULT·19+) 콘텐츠와 그 흔적(플랫폼 제한·성인 인증 잠금·19+ 배지)은
 *   서버 설정 `android.store.adult_content` 가 켜졌을 때만 띄운다(기본 꺼짐).
 *
 * 두 값 모두 키가 없거나 읽을 수 없으면 꺼짐 — 서버가 아무것도 안 보내면 Play 심사 때와 같다.
 * 정책이 바뀌어도 새 빌드·재심사 없이 서버 값만 바꾸면 된다.
 *
 * 돈을 받는 길(크레딧 충전·플랜·모닝콜 월 요금)은 여기가 아니라 [canTopUp] — 앱에 Play 결제가
 * 실제로 붙어야([DokiConfig.PAYMENTS_ENABLED]) 열 수 있어서 빌드 상수와 함께 묶는다.
 *
 * 서버도 같은 것을 거르지만, 구버전 서버·캐시된 응답에서도 새지 않게 앱에서 한 번 더 거른다.
 * 판정 함수는 sells·adult 를 인자로 받는 순수 함수라 JVM 단위 테스트에서 그대로 돈다.
 */
object StorePolicy {
    /**
     * 디지털 상품 판매·가격 표시. [RemoteConfig.current] 를 읽으므로 Compose 에서 읽으면
     * 서버 값이 늦게 와도 다시 그린다. 목록 필터는 불러올 때 적용되므로 다음에 불러올 때 반영된다.
     */
    val sellsDigitalGoods: Boolean get() = RemoteConfig.current.androidSellsDigitalGoods

    /** 성인 콘텐츠(ADULT 등급·성인 인증 잠금·19+ 배지). */
    val adultContentEnabled: Boolean get() = RemoteConfig.current.androidAdultContent

    /**
     * 크레딧 충전·플랜·구독 요금처럼 실제 돈을 받는 진입점. 판매가 켜져 있어도 Play 결제가
     * 앱에 붙지 않은 빌드([DokiConfig.PAYMENTS_ENABLED] false)에서는 갈 곳이 없으니 열지 않는다.
     */
    val canTopUp: Boolean get() = DokiConfig.PAYMENTS_ENABLED && sellsDigitalGoods

    /** 성인·플랫폼 제한 잠금 사유. 성인 콘텐츠가 꺼져 있으면 이 사유로 잠긴 항목은 흔적도 남기지 않는다. */
    internal val adultLockReasons = setOf("platform_restricted", "adult_required", "identity_required", "identity_verification_required")

    private fun isAdult(rating: String?) = rating.equals("ADULT", ignoreCase = true)

    fun allows(short: ShortItem, sells: Boolean = sellsDigitalGoods, adult: Boolean = adultContentEnabled): Boolean =
        (adult || !isAdult(short.audienceRating)) && (sells || short.paidOffer == null && !(short.paid.isPaid && short.paid.locked))

    fun allows(post: DokiPost, sells: Boolean = sellsDigitalGoods, adult: Boolean = adultContentEnabled): Boolean =
        (adult || !isAdult(post.audienceRating)) && (sells || post.paidOffer == null && !(post.paid.isPaid && post.paid.locked))

    fun allows(action: CallActionItem, sells: Boolean = sellsDigitalGoods, adult: Boolean = adultContentEnabled): Boolean {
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

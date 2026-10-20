package com.dokilabs.android

import com.dokilabs.android.data.CallActionItem
import com.dokilabs.android.data.ChatMessage
import com.dokilabs.android.data.ChatPhoto
import com.dokilabs.android.data.DokiCharacter
import com.dokilabs.android.data.DokiPost
import com.dokilabs.android.data.MessageKind
import com.dokilabs.android.data.PaidFields
import com.dokilabs.android.data.RemoteConfig
import com.dokilabs.android.data.RemoteConfigValues
import com.dokilabs.android.data.ShortItem
import com.dokilabs.android.data.StorePolicy
import com.dokilabs.android.ui.DokiConfig
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class StorePolicyTest {
    private val character = DokiCharacter("1", "A", "a", "", "0", 0, true, 0f)
    private val lockedPaid = PaidFields(isPaid = true, locked = true, productId = 7, priceVersion = 1, unlockCost = 30)
    private fun short(paid: PaidFields = PaidFields(), rating: String = "ALL") =
        ShortItem(1, character, "", "", 0, 0, videoUrl = "v", paid = paid, audienceRating = rating)
    private fun action(locked: Boolean = false, reason: String? = null, rating: String = "ALL", price: Int? = null, owned: Boolean = false) =
        CallActionItem(1, "x", "", null, null, "aegyo", "free", rating, "ref", locked, reason, owned, price)

    @Test fun defaultsMatchPlayReview() {
        // 서버 값이 없으면(앱 첫 실행·설정 받기 실패) Play 심사 때와 같이 팔지도, 성인 콘텐츠를 보이지도 않는다.
        assertFalse(RemoteConfigValues().androidSellsDigitalGoods)
        assertFalse(RemoteConfigValues().androidAdultContent)
        // 인앱결제 원격 스위치도 기본은 꺼짐 — 서버가 켜기 전까지 충전 진입점은 열리지 않는다.
        assertFalse(RemoteConfigValues().iapEnabled)
        // 플랜·월 요금은 Play 결제가 붙지 않았다. 크레딧 충전과 별개로 계속 닫혀 있어야 한다.
        assertFalse(DokiConfig.PLANS_ENABLED)
    }

    @Test fun topUpNeedsBuildConstantAndBothRemoteFlags() {
        val before = RemoteConfig.current
        try {
            RemoteConfig.setForTest(RemoteConfigValues(mapOf("android.store.sells_digital_goods" to "true")))
            assertFalse(StorePolicy.canTopUp)
            RemoteConfig.setForTest(RemoteConfigValues(mapOf("payment.iap_enabled" to "true")))
            assertFalse(StorePolicy.canTopUp)
            RemoteConfig.setForTest(RemoteConfigValues(mapOf(
                "android.store.sells_digital_goods" to "true",
                "payment.iap_enabled" to "true",
            )))
            assertTrue(StorePolicy.canTopUp == DokiConfig.PAYMENTS_ENABLED)
            // 크레딧 충전이 열려도 플랜·월 요금은 열리지 않는다.
            assertFalse(StorePolicy.sellsPlans)
        } finally {
            RemoteConfig.setForTest(before)
        }
    }

    @Test fun runtimeFlagsFollowRemoteConfig() {
        val before = RemoteConfig.current
        try {
            assertFalse(StorePolicy.sellsDigitalGoods)
            assertFalse(StorePolicy.adultContentEnabled)
            assertFalse(StorePolicy.allows(short(lockedPaid)))
            assertFalse(StorePolicy.allows(short(rating = "ADULT")))

            RemoteConfig.setForTest(RemoteConfigValues(mapOf(
                "android.store.sells_digital_goods" to "true",
                "android.store.adult_content" to "1",
            )))
            assertTrue(StorePolicy.sellsDigitalGoods)
            assertTrue(StorePolicy.adultContentEnabled)
            // 기본 인자도 같은 값을 따른다.
            assertTrue(StorePolicy.allows(short(lockedPaid)))
            assertTrue(StorePolicy.allows(short(rating = "ADULT")))
            assertTrue(StorePolicy.allows(action(locked = true, reason = "purchase_required", price = 50)))
            // 판매가 켜져도 인앱결제 스위치(payment.iap_enabled)가 꺼져 있으면 충전 길을 열지 않는다.
            assertFalse(StorePolicy.canTopUp)
        } finally {
            RemoteConfig.setForTest(before)
        }
    }

    @Test fun flagsAreIndependent() {
        // 판매만 켜면 유료는 보이지만 성인은 그대로 숨는다.
        assertTrue(StorePolicy.allows(short(lockedPaid), sells = true, adult = false))
        assertFalse(StorePolicy.allows(short(lockedPaid, rating = "ADULT"), sells = true, adult = false))
        assertFalse(StorePolicy.allows(action(locked = true, reason = "identity_verification_required"), sells = true, adult = false))
        // 성인만 켜면 성인 무료 항목은 보이지만 안 산 유료는 숨는다.
        assertTrue(StorePolicy.allows(short(rating = "ADULT"), sells = false, adult = true))
        assertFalse(StorePolicy.allows(short(lockedPaid, rating = "ADULT"), sells = false, adult = true))
        assertTrue(StorePolicy.allows(action(locked = true, reason = "identity_verification_required"), sells = false, adult = true))
        assertTrue(StorePolicy.allows(action(rating = "ADULT"), sells = false, adult = true))
        assertFalse(StorePolicy.allows(action(locked = true, reason = "purchase_required", price = 50, rating = "ADULT"), sells = false, adult = true))
        // 둘 다 켜면 iOS 와 같이 전부 보인다.
        assertTrue(StorePolicy.allows(action(locked = true, reason = "purchase_required", price = 50, rating = "ADULT"), sells = true, adult = true))
        assertTrue(StorePolicy.allows(action(locked = true, reason = "platform_restricted"), sells = true, adult = true))
    }

    @Test fun lockedPaidAndAdultShortsAreHidden() {
        assertTrue(StorePolicy.allows(short(), sells = false, adult = false))
        assertFalse(StorePolicy.allows(short(lockedPaid), sells = false, adult = false))
        assertFalse(StorePolicy.allows(short(rating = "ADULT"), sells = false, adult = false))
        // 이미 산(열린) 유료 편은 남긴다.
        assertTrue(StorePolicy.allows(short(PaidFields(isPaid = true, locked = false)), sells = false, adult = false))
        assertTrue(StorePolicy.allows(short(lockedPaid), sells = true, adult = false))
    }

    @Test fun lockedPaidPostsAreHidden() {
        val post = DokiPost(1, "1", "A", "", null, 0)
        assertTrue(StorePolicy.allows(post, sells = false, adult = false))
        assertFalse(StorePolicy.allows(post.copy(paid = lockedPaid), sells = false, adult = false))
        assertFalse(StorePolicy.allows(post.copy(audienceRating = "ADULT"), sells = false, adult = false))
        assertTrue(StorePolicy.allows(post.copy(paid = lockedPaid), sells = true, adult = false))
        assertTrue(StorePolicy.allows(post.copy(audienceRating = "ADULT"), sells = false, adult = true))
    }

    @Test fun specialActionsWithoutPurchaseOrAdultGateStay() {
        assertTrue(StorePolicy.allows(action(), sells = false, adult = false))
        assertFalse(StorePolicy.allows(action(locked = true, reason = "purchase_required", price = 50), sells = false, adult = false))
        assertTrue(StorePolicy.allows(action(locked = false, reason = null, price = 50, owned = true), sells = false, adult = false))
        assertFalse(StorePolicy.allows(action(locked = true, reason = "platform_restricted"), sells = false, adult = false))
        assertFalse(StorePolicy.allows(action(locked = true, reason = "identity_verification_required"), sells = false, adult = false))
        assertFalse(StorePolicy.allows(action(rating = "ADULT"), sells = false, adult = false))
    }

    @Test fun lockedChatPhotosAreHidden() {
        val text = ChatMessage(1, false, "hi")
        val open = ChatMessage(2, false, "", MessageKind.Photo, photo = ChatPhoto("u", null, false, null))
        val locked = ChatMessage(3, false, "", MessageKind.Photo, photo = ChatPhoto(null, null, true, 20))
        assertTrue(StorePolicy.allows(text, sells = false))
        assertTrue(StorePolicy.allows(open, sells = false))
        assertFalse(StorePolicy.allows(locked, sells = false))
        assertTrue(StorePolicy.allows(locked, sells = true))
    }

    @Test fun serverAdultSwitchOpensLockedAdultItems() {
        val before = RemoteConfig.current
        try {
            // 서버 스위치(`android.adult_content_enabled`) 하나로 잠긴 성인 편이 목록에 남는다(자물쇠로 그린다).
            RemoteConfig.setForTest(RemoteConfigValues(mapOf("android.adult_content_enabled" to "true")))
            assertTrue(StorePolicy.adultContentEnabled)
            assertTrue(StorePolicy.allows(short(rating = "ADULT")))
            RemoteConfig.setForTest(RemoteConfigValues())
            assertFalse(StorePolicy.adultContentEnabled)
            assertFalse(StorePolicy.allows(short(rating = "ADULT")))
        } finally {
            RemoteConfig.setForTest(before)
        }
    }
}

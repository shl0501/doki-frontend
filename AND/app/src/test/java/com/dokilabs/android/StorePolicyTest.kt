package com.dokilabs.android

import com.dokilabs.android.data.CallActionItem
import com.dokilabs.android.data.ChatMessage
import com.dokilabs.android.data.ChatPhoto
import com.dokilabs.android.data.DokiCharacter
import com.dokilabs.android.data.DokiPost
import com.dokilabs.android.data.MessageKind
import com.dokilabs.android.data.PaidFields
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

    @Test fun androidBuildDoesNotSell() {
        // Play 결제가 없는 동안 이 값이 켜지면 가격·구매가 다시 보인다.
        assertFalse(DokiConfig.PAYMENTS_ENABLED)
        assertFalse(StorePolicy.ADULT_CONTENT_ENABLED)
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
    }
}

package com.dokilabs.android

import com.dokilabs.android.data.PaidFields
import com.dokilabs.android.data.PaidOffer
import com.dokilabs.android.data.PurchaseFailure
import com.dokilabs.android.data.paidOfferOf
import com.dokilabs.android.data.purchaseFailureOf
import com.dokilabs.android.data.purchaseRequestBody
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** 유료 콘텐츠 판단. 웹 `domain/paidContent.test` 와 같은 규칙이다. */
class PaidContentTest {

    @Test
    fun `잠긴 유료 콘텐츠만 상품이 된다`() {
        val full = PaidFields(isPaid = true, locked = true, productId = 7, priceVersion = 2, unlockCost = 30)
        assertEquals(PaidOffer(7, 2, 30), paidOfferOf(full))
        assertNull(paidOfferOf(full.copy(locked = false)))
        assertNull(paidOfferOf(full.copy(isPaid = false)))
        assertNull(paidOfferOf(full.copy(productId = null)))
        assertNull(paidOfferOf(full.copy(priceVersion = 0)))
        assertNull(paidOfferOf(full.copy(unlockCost = 0)))
        assertNull(paidOfferOf(PaidFields()))
    }

    @Test
    fun `구매 본문은 가격과 가격판을 함께 보낸다`() {
        val body = JSONObject(purchaseRequestBody(PaidOffer(7, 2, 30)))
        assertEquals(30, body.getInt("expected_credit_price"))
        assertEquals(2, body.getInt("expected_price_version"))
    }

    @Test
    fun `서버 오류를 화면이 할 일로 바꾼다`() {
        assertEquals(
            PurchaseFailure.Insufficient(30, 12),
            purchaseFailureOf("""HTTP 402: {"detail":{"code":"INSUFFICIENT_CREDIT","required":30,"available":12}}"""),
        )
        assertEquals(PurchaseFailure.Verify, purchaseFailureOf("""HTTP 403: {"detail":{"code":"IDENTITY_VERIFICATION_REQUIRED"}}"""))
        assertEquals(PurchaseFailure.Minor, purchaseFailureOf("""HTTP 403: {"detail":{"code":"ADULT_REQUIRED"}}"""))
        assertEquals(PurchaseFailure.PriceChanged, purchaseFailureOf("""HTTP 409: {"detail":{"code":"PRICE_CHANGED","message":"x"}}"""))
        assertEquals(PurchaseFailure.PriceChanged, purchaseFailureOf("""HTTP 409: {"detail":{"code":"PRICE_VERSION_MISMATCH"}}"""))
        assertEquals(PurchaseFailure.Login, purchaseFailureOf("HTTP 401: {}"))
        assertEquals(PurchaseFailure.Insufficient(null, null), purchaseFailureOf("HTTP 402: not json"))
        assertEquals(PurchaseFailure.Other, purchaseFailureOf("timeout"))
        assertEquals(PurchaseFailure.Other, purchaseFailureOf(null))
    }
}

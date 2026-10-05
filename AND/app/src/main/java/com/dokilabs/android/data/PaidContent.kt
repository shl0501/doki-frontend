package com.dokilabs.android.data

import org.json.JSONObject

/*
 * 유료 콘텐츠(숏츠 한 편 = 같은 게시글). 웹 `domain/paidContent.ts` 와 같은 규칙이다.
 *
 * 무엇이 유료인지·얼마인지·잠겼는지는 **전부 서버 필드로만** 정한다. 앱에 상품 목록을 두지
 * 않으므로 유료 콘텐츠를 더하고 고치고 빼도 앱을 다시 낼 필요가 없다.
 */

/** 서버가 숏츠·게시글에 실어 주는 유료 필드. */
data class PaidFields(
    val isPaid: Boolean = false,
    val locked: Boolean = false,
    val productId: Int? = null,
    val priceVersion: Int? = null,
    val unlockCost: Int? = null,
)

/** 유료 콘텐츠 한 편을 사는 데 필요한 값. */
data class PaidOffer(val productId: Int, val priceVersion: Int, val price: Int)

/** 잠긴 유료 콘텐츠의 상품. 이미 샀거나 무료면 null, 상품 정보가 모자라도 null(살 수 없다). */
fun paidOfferOf(fields: PaidFields): PaidOffer? {
    if (!fields.isPaid || !fields.locked) return null
    val productId = fields.productId?.takeIf { it > 0 } ?: return null
    val priceVersion = fields.priceVersion?.takeIf { it > 0 } ?: return null
    val price = fields.unlockCost?.takeIf { it > 0 } ?: return null
    return PaidOffer(productId, priceVersion, price)
}

/** `POST /products/{id}/purchase` 본문. 서버가 가격·가격판이 바뀌었으면 409 로 막는다. */
fun purchaseRequestBody(offer: PaidOffer): String =
    JSONObject()
        .put("expected_credit_price", offer.price)
        .put("expected_price_version", offer.priceVersion)
        .toString()

/** 구매 실패를 화면이 할 일로 바꾼 것. */
sealed interface PurchaseFailure {
    data class Insufficient(val required: Int?, val available: Int?) : PurchaseFailure
    data object Login : PurchaseFailure
    data object Verify : PurchaseFailure
    data object Minor : PurchaseFailure
    data object PriceChanged : PurchaseFailure
    data object Other : PurchaseFailure
}

/**
 * [com.dokilabs.android.network.DokiApiClient] 가 던지는 `"HTTP 402: {...}"` 를 읽는다.
 * 서버 모양은 FastAPI 의 `{"detail": {"code": "...", ...}}` 다.
 */
fun purchaseFailureOf(message: String?): PurchaseFailure {
    val text = message?.trim().orEmpty()
    val match = Regex("""^HTTP (\d+):\s*(.*)$""", RegexOption.DOT_MATCHES_ALL).find(text)
    val status = match?.groupValues?.get(1)?.toIntOrNull()
    val detail = match?.groupValues?.get(2)
        ?.let { body -> runCatching { JSONObject(body).optJSONObject("detail") }.getOrNull() }
    val code = detail?.optString("code")?.takeIf { it.isNotBlank() }
        ?: listOf("INSUFFICIENT_CREDIT", "IDENTITY_VERIFICATION_REQUIRED", "ADULT_REQUIRED", "PRICE_CHANGED")
            .firstOrNull { it in text }
    fun JSONObject.intOrNull(key: String): Int? = if (has(key) && !isNull(key)) optInt(key) else null
    return when (code) {
        "INSUFFICIENT_CREDIT" -> PurchaseFailure.Insufficient(detail?.intOrNull("required"), detail?.intOrNull("available"))
        "IDENTITY_VERIFICATION_REQUIRED" -> PurchaseFailure.Verify
        "ADULT_REQUIRED" -> PurchaseFailure.Minor
        "PRICE_CHANGED" -> PurchaseFailure.PriceChanged
        else -> when (status) {
            401 -> PurchaseFailure.Login
            402 -> PurchaseFailure.Insufficient(null, null)
            409 -> PurchaseFailure.PriceChanged
            else -> PurchaseFailure.Other
        }
    }
}

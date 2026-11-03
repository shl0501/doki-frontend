package com.dokilabs.android.billing

import java.math.BigDecimal
import java.math.RoundingMode

/** Prices must come from Play for the current billing country, never a KRW conversion. */
data class CreditPriceQuote(val credits: Int, val priceMicros: Long, val currency: String)
data class SubscriptionPlan(
    val productId: String,
    val title: String,
    val dailyMessages: Int,
    val dailyCallSeconds: Int,
    val monthlyCredits: Int,
    val basePlanId: String = "monthly",
)
data class SubscriptionCatalog(val plans: List<SubscriptionPlan>, val messageCredits: Int, val callMinuteCredits: Int)
data class SubscriptionStatus(
    val active: Boolean,
    val remainingMessages: Int,
    val remainingSeconds: Int,
    val expiresAt: String?,
    val autoRenewing: Boolean,
    /** 서버 `plan_code`(= 상품 id). 옛 서버는 주지 않는다. */
    val planCode: String? = null,
    /** 오늘 총량. 0 이면 모른다(옛 서버) — 남은 양만 보여 준다. */
    val dailyMessages: Int = 0,
    val dailySeconds: Int = 0,
)
data class SubscriptionOffer(
    val plan: SubscriptionPlan,
    val formattedPrice: String,
    val priceMicros: Long,
    val currency: String,
    val purchaseReady: Boolean = false,
)
data class SubscriptionPrepared(val accountId: String, val change: String?)

/** 서버 `routes/subscriptions.is_upgrade` 와 같은 규칙: 매일 통화·문자가 모두 줄지 않고 하나라도 늘면 상위 플랜. */
fun isUpgrade(held: SubscriptionPlan, wanted: SubscriptionPlan): Boolean =
    wanted.productId != held.productId &&
        wanted.dailyCallSeconds >= held.dailyCallSeconds && wanted.dailyMessages >= held.dailyMessages &&
        (wanted.dailyCallSeconds != held.dailyCallSeconds || wanted.dailyMessages != held.dailyMessages)

data class SubscriptionSaving(val equivalentCredits: Long, val comparisonMicros: Long, val percent: Int)

/**
 * Conservative comparison against the lowest current credit unit price, including bonus credits.
 * This is an equivalent usage value, NOT a previous subscription price or cash balance.
 * Floor savings rather than exaggerating; suppress claims for missing or mixed-currency quotes.
 */
fun subscriptionSaving(
    offer: SubscriptionOffer,
    creditQuotes: List<CreditPriceQuote>,
    messageCredits: Int,
    callMinuteCredits: Int,
    days: Int = 30,
): SubscriptionSaving? {
    val p = offer.plan
    if (offer.priceMicros <= 0 || offer.currency.isBlank() || days !in 28..31 ||
        messageCredits <= 0 || callMinuteCredits <= 0 || p.dailyMessages < 0 ||
        p.dailyCallSeconds < 0 || p.dailyCallSeconds % 60 != 0 || p.monthlyCredits < 0) return null
    val quotes = creditQuotes.filter { it.currency == offer.currency && it.credits > 0 && it.priceMicros > 0 }
    if (quotes.isEmpty()) return null
    val equivalent = Math.addExact(
        Math.multiplyExact(days.toLong(), p.dailyMessages.toLong() * messageCredits + p.dailyCallSeconds.toLong() / 60 * callMinuteCredits),
        p.monthlyCredits.toLong(),
    )
    val unit = quotes.minOf { BigDecimal.valueOf(it.priceMicros).divide(BigDecimal.valueOf(it.credits.toLong()), 12, RoundingMode.DOWN) }
    val comparison = unit.multiply(BigDecimal.valueOf(equivalent)).setScale(0, RoundingMode.DOWN).longValueExact()
    if (comparison <= offer.priceMicros) return null
    val percent = BigDecimal.valueOf(comparison - offer.priceMicros).multiply(BigDecimal.valueOf(100))
        .divide(BigDecimal.valueOf(comparison), 0, RoundingMode.DOWN).toInt()
    return if (percent in 1..99) SubscriptionSaving(equivalent, comparison, percent) else null
}

/** Format the comparison in the store's currency, never a converted or invented list price. */
fun formatComparisonPrice(micros: Long, currencyCode: String, locale: java.util.Locale): String {
    val currency = java.util.Currency.getInstance(currencyCode)
    val digits = currency.defaultFractionDigits.coerceAtLeast(0)
    return java.text.NumberFormat.getCurrencyInstance(locale).apply {
        this.currency = currency
        minimumFractionDigits = digits
        maximumFractionDigits = digits
        roundingMode = RoundingMode.DOWN
    }.format(BigDecimal.valueOf(micros, 6))
}

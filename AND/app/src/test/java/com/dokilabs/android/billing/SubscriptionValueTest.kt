package com.dokilabs.android.billing

import org.junit.Assert.*
import org.junit.Test

class SubscriptionValueTest {
    private val plan = SubscriptionPlan("ping_daily", "PING Daily", 10, 180, 300)
    private val offer = SubscriptionOffer(plan, "₩5,900", 5900L * 1000000, "KRW")
    @Test fun dailyEquals6000CreditsAndUsesCheapestPackageIncludingBonus() {
        val result = subscriptionSaving(offer, listOf(CreditPriceQuote(550, 5000L * 1000000, "KRW"), CreditPriceQuote(6500, 50000L * 1000000, "KRW")), 10, 30)!!
        assertEquals(6000L, result.equivalentCredits)
        assertEquals(87, result.percent)
    }
    @Test fun missingPricesNeverInventDiscount() {
        assertNull(subscriptionSaving(offer, emptyList(), 10, 30))
        assertNull(subscriptionSaving(offer, listOf(CreditPriceQuote(550, 650L * 1000000, "JPY")), 10, 30))
        assertNull(subscriptionSaving(offer, listOf(CreditPriceQuote(550, 5000L * 1000000, "KRW")), 0, 30))
    }
    @Test fun comparisonDoesNotPretendAllMonthsHave30Days() {
        val q = listOf(CreditPriceQuote(550, 5000L * 1000000, "KRW"))
        assertEquals(5620L, subscriptionSaving(offer, q, 10, 30, 28)!!.equivalentCredits)
        assertEquals(6190L, subscriptionSaving(offer, q, 10, 30, 31)!!.equivalentCredits)
    }
    @Test fun noSavingClaimWhenCreditsAreCheaper() {
        assertNull(subscriptionSaving(offer, listOf(CreditPriceQuote(6500, 1000L * 1000000, "KRW")), 10, 30))
    }
    @Test fun comparisonPriceUsesStoreCurrencyDigitsAndDoesNotRoundUp() {
        assertEquals("₩46,153", formatComparisonPrice(46_153_846_153L, "KRW", java.util.Locale.KOREA))
        assertEquals("$4.39", formatComparisonPrice(4_399_999L, "USD", java.util.Locale.US))
        assertEquals("￥760", formatComparisonPrice(760_999_999L, "JPY", java.util.Locale.JAPAN))
    }

    @Test fun upgradeMeansNoDailyBenefitShrinksAndOneGrows() {
        val daily = SubscriptionPlan("ping_daily", "PING Daily", 10, 180, 300)
        val plus = SubscriptionPlan("ping_plus", "PING Plus", 25, 300, 600)
        assertTrue(isUpgrade(daily, plus))
        assertFalse(isUpgrade(plus, daily))
        assertFalse(isUpgrade(daily, daily))
        assertFalse(isUpgrade(daily, SubscriptionPlan("odd", "Odd", 30, 120, 900)))
    }
}

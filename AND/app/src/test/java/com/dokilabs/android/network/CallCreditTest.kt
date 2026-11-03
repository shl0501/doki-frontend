package com.dokilabs.android.network

import com.dokilabs.android.data.CallActionList
import com.dokilabs.android.data.GIRLFRIEND_REQUIRED_REASON
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** 통화 크레딧 계약(2026-10-21): 402 읽기·분당 과금 읽기·tick 일정·특별행동 잠금 읽기. */
class CallCreditTest {
    @Test fun consentOnlyAcceptsMatchingStatusAndPositivePrice() {
        assertEquals(30, callCreditConsentFrom("""HTTP 402: {"detail":{"code":"CALL_CREDIT_CONSENT_REQUIRED","per_minute":30}}"""))
        assertEquals(40, callCreditConsentFrom("""HTTP 409: {"detail":{"code":"PRICE_CHANGED","per_minute":40}}"""))
        assertNull(callCreditConsentFrom("""HTTP 500: {"detail":{"code":"CALL_CREDIT_CONSENT_REQUIRED","per_minute":30}}"""))
        assertNull(callCreditConsentFrom("""HTTP 402: {"detail":{"code":"CALL_CREDIT_CONSENT_REQUIRED"}}"""))
        assertNull(callCreditConsentFrom("""HTTP 402: {"detail":{"code":"INSUFFICIENT_CREDIT","per_minute":30}}"""))
        assertNull(callCreditConsentFrom("HTTP 402: <html>"))
    }

    @Test fun subscriptionSlotsStillTickWithoutChargingCredits() {
        val billing = CallBilling.parse(JSONObject("""{"per_minute":30,"funding_source":"subscription","allowance_remaining_seconds":120,"billed_until":"2026-11-04T00:01:00Z","billed_minutes":0}"""))!!
        assertTrue(billing.active)
        assertEquals("subscription", billing.fundingSource)
        assertEquals(120, billing.allowanceRemainingSeconds)
        assertEquals(0, billing.billedMinutes)
    }

    @Test fun readsInsufficientCreditWithAmounts() {
        val message = """HTTP 402: {"detail":{"code":"INSUFFICIENT_CREDIT","message":"부족","required":30,"available":10}}"""
        assertEquals(CreditShortfall(required = 30, available = 10), insufficientCreditFrom(message))
    }

    @Test fun amountsAreOptional() {
        assertEquals(CreditShortfall(null, null), insufficientCreditFrom("""HTTP 402: {"detail":{"code":"INSUFFICIENT_CREDIT"}}"""))
        assertEquals(CreditShortfall(30, null), insufficientCreditFrom("""HTTP 402: {"detail":{"code":"INSUFFICIENT_CREDIT","required":30,"available":null}}"""))
    }

    @Test fun ignoresOtherCodesStatusesAndJunk() {
        assertNull(insufficientCreditFrom("""HTTP 402: {"detail":{"code":"PAYMENT_REQUIRED"}}"""))
        assertNull(insufficientCreditFrom("""HTTP 403: {"detail":{"code":"INSUFFICIENT_CREDIT","required":30}}"""))
        assertNull(insufficientCreditFrom("""HTTP 402: {"detail":"Payment Required"}"""))
        assertNull(insufficientCreditFrom("HTTP 402: <html>"))
        assertNull(insufficientCreditFrom("timeout"))
        assertNull(insufficientCreditFrom(null))
    }

    @Test fun parsesBillingFromCallStart() {
        val billing = CallBilling.parse(JSONObject("""{"per_minute":30,"billed_until":"2026-10-21T12:01:00+00:00","billed_minutes":1}"""))!!
        assertEquals(30, billing.perMinute)
        assertEquals(1, billing.billedMinutes)
        assertEquals(java.time.Instant.parse("2026-10-21T12:01:00Z").toEpochMilli(), billing.billedUntilMs)
        assertTrue(billing.active)
        assertNull(billing.creditBalance)
    }

    @Test fun parsesTickResponseVariants() {
        val tick = CallBilling.parse(JSONObject("""{"billed_until":"2026-10-21T12:02:00.123456Z","billed_minutes":2,"per_minute":30,"credit_balance":140}"""))!!
        assertEquals(140, tick.creditBalance)
        assertEquals(java.time.Instant.parse("2026-10-21T12:02:00.123Z").toEpochMilli(), tick.billedUntilMs)
        // 여자친구 통화가 아니거나 가격 0.
        val free = CallBilling.parse(JSONObject("""{"per_minute":0,"billed_until":null,"billed_minutes":0}"""))!!
        assertFalse(free.active)
        assertNull(CallBilling.parse(null))
        // 시간대 없는 값은 UTC.
        assertEquals(java.time.Instant.parse("2026-10-21T12:00:00Z").toEpochMilli(), CallBilling.parseIsoMillis("2026-10-21T12:00:00"))
        assertNull(CallBilling.parseIsoMillis("not a date"))
    }

    @Test fun ticksFiveSecondsBeforeBilledUntil() {
        val now = 1_000_000L
        val billing = CallBilling(perMinute = 30, billedUntilMs = now + 60_000, billedMinutes = 1)
        assertEquals(55_000L, CallTickSchedule.delayMs(billing, now))
    }

    @Test fun neverSpinsWhenAlreadyDueOrClockIsAhead() {
        val now = 1_000_000L
        val due = CallBilling(perMinute = 30, billedUntilMs = now + 2_000, billedMinutes = 1)
        assertEquals(CallTickSchedule.MIN_GAP_MS, CallTickSchedule.delayMs(due, now))
        val past = CallBilling(perMinute = 30, billedUntilMs = now - 30_000, billedMinutes = 1)
        assertEquals(CallTickSchedule.MIN_GAP_MS, CallTickSchedule.delayMs(past, now))
    }

    @Test fun noTickWithoutBilling() {
        assertNull(CallTickSchedule.delayMs(null, 0))
        assertNull(CallTickSchedule.delayMs(CallBilling(0, null, 0), 0))
        assertNull(CallTickSchedule.delayMs(CallBilling(30, null, 0), 0))
        assertNull(CallTickSchedule.delayMs(CallBilling(0, 60_000, 1), 0))
    }

    @Test fun readsGirlfriendLockOnActionList() {
        val locked = CallActionList.parseMeta(JSONObject("""{"actions":[],"girlfriend":false,"locked_reason":"girlfriend_required"}"""), emptyList())
        assertEquals(false, locked.girlfriend)
        assertEquals(GIRLFRIEND_REQUIRED_REASON, locked.lockedReason)
        assertTrue(locked.girlfriendLocked)

        val open = CallActionList.parseMeta(JSONObject("""{"actions":[],"girlfriend":true,"locked_reason":null}"""), emptyList())
        assertEquals(true, open.girlfriend)
        assertFalse(open.girlfriendLocked)

        // 구버전 서버: 두 값이 없으면 예전 동작(잠금 없음).
        val legacy = CallActionList.parseMeta(JSONObject("""{"actions":[]}"""), emptyList())
        assertNull(legacy.girlfriend)
        assertNull(legacy.lockedReason)
        assertFalse(legacy.girlfriendLocked)
    }
}

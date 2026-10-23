package com.dokilabs.android.data

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class FeedbackTest {
    @Test
    fun asksOnlyWhenEnabledAndNotSubmitted() {
        assertTrue(FeedbackStatus.parse("""{"enabled":true,"reward":30,"submitted":false}""")!!.shouldAsk)
        assertFalse(FeedbackStatus.parse("""{"enabled":true,"reward":30,"submitted":true}""")!!.shouldAsk)
        assertFalse(FeedbackStatus.parse("""{"enabled":false,"reward":30,"submitted":false}""")!!.shouldAsk)
        // 서버가 ask 를 주면 그것만 따른다(닫은 지 며칠 안 됐거나 세 번 닫았으면 false).
        assertFalse(FeedbackStatus.parse("""{"enabled":true,"reward":30,"submitted":false,"ask":false}""")!!.shouldAsk)
        assertTrue(FeedbackStatus.parse("""{"enabled":true,"reward":30,"submitted":false,"ask":true}""")!!.shouldAsk)
        assertNull(FeedbackStatus.parse("""{"detail":"x"}"""))
        assertNull(FeedbackStatus.parse("not json"))
    }

    @Test
    fun parsesClaim() {
        val claim = FeedbackClaim.parse("""{"granted":30,"already":false,"credit_balance":130}""")!!
        assertEquals(FeedbackClaim(30, false, 130), claim)
        assertEquals(FeedbackClaim(0, true, null), FeedbackClaim.parse("""{"granted":0,"already":true}"""))
    }

    @Test
    fun bodyClampsRatingAndDropsBlankComment() {
        val body = JSONObject(FeedbackClaim.body(9, "   ", "es"))
        assertEquals(5, body.getInt("rating"))
        assertTrue(body.isNull("comment"))
        assertEquals("android", body.getString("platform"))
        assertEquals("es", body.getString("locale"))
    }

    @Test
    fun storeReviewOnlyForHighRatings() {
        assertFalse(FeedbackClaim.asksStoreReview(3))
        assertTrue(FeedbackClaim.asksStoreReview(4))
    }
}

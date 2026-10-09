package com.dokilabs.android.data

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.util.Base64

class MorningCallOptionsTest {
    @Test fun weekdayLabels() {
        assertEquals("매일", MorningCallSchedule.weekdaysLabel((0..6).toSet()))
        assertEquals("평일", MorningCallSchedule.weekdaysLabel(setOf(4, 3, 2, 1, 0)))
        assertEquals("주말", MorningCallSchedule.weekdaysLabel(setOf(6, 5)))
        assertEquals("월·수·금", MorningCallSchedule.weekdaysLabel(setOf(4, 0, 2)))
        assertEquals("평일 오전 7:05", MorningCallSchedule(425, (0..4).toSet()).summary)
    }

    @Test fun toggleKeepsAtLeastOneDay() {
        val only = MorningCallSchedule(420, setOf(2))
        assertSame(only, only.toggling(2))
        assertEquals(setOf(0, 2), only.toggling(0).weekdays)
        assertEquals(setOf(0), only.toggling(0).toggling(2).weekdays)
        assertSame(only, only.toggling(7))
    }

    @Test(expected = IllegalArgumentException::class) fun emptyWeekdaysRejected() {
        MorningCallSchedule(420, emptySet())
    }

    @Test fun parsesServerRowAndFallsBackToEveryDay() {
        val row = JSONObject("""{"character_id":7,"hour":6,"minute":30,"enabled":true,"weekdays":[0,2,4]}""")
        assertEquals(MorningCallSchedule(390, setOf(0, 2, 4)), MorningCallSchedule.fromJson(row))
        val legacy = JSONObject("""{"character_id":7,"hour":6,"minute":30,"enabled":true}""")
        assertEquals(MorningCallSchedule.EVERY_DAY, MorningCallSchedule.fromJson(legacy).weekdays)
        assertEquals("[0,2,4]", MorningCallSchedule.weekdaysJson(setOf(4, 0, 2)).toString())
    }

    @Test fun ringingPatternRepeatsForever() {
        assertEquals(0, MorningCallRinging.REPEAT_FROM)
        assertTrue(MorningCallRinging.REPEAT_FROM in MorningCallRinging.PATTERN.indices)
        assertTrue(MorningCallRinging.PATTERN.drop(1).all { it > 0 })
    }

    @Test fun backgroundSampleSizeKeepsLongSideNearLimit() {
        assertEquals(1, MorningCallBackground.sampleSize(1200, 1600))
        assertEquals(1, MorningCallBackground.sampleSize(3000, 2000))
        assertEquals(2, MorningCallBackground.sampleSize(4032, 3024))
        assertEquals(4, MorningCallBackground.sampleSize(8000, 6000))
    }

    @Test fun memberKeyReadsJwtSubjectOnly() {
        fun token(payload: String) = "h." + Base64.getUrlEncoder().withoutPadding().encodeToString(payload.toByteArray()) + ".s"
        assertEquals("42", MorningCallBackground.memberKey(token("""{"sub":"42"}""")))
        assertNull(MorningCallBackground.memberKey(token("""{"sub":"../x"}""")))
        assertNull(MorningCallBackground.memberKey(token("""{"x":1}""")))
        assertNull(MorningCallBackground.memberKey("garbage"))
        assertNull(MorningCallBackground.memberKey(null))
    }
}

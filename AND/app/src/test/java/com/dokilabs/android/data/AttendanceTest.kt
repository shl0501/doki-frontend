package com.dokilabs.android.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** MY 탭 출석 보상 응답 읽기(크레딧 계약 "추가 2"). */
class AttendanceTest {
    @Test fun readsStatusBeforeCheckIn() {
        val status = AttendanceStatus.parse(
            """{"enabled":true,"rewards":[10,10,20,20,30,30,50],"checked_today":false,"today_day":3,"today_reward":20,"streak":2,"credit_balance":340}""",
        )!!
        assertTrue(status.enabled)
        assertEquals(listOf(10, 10, 20, 20, 30, 30, 50), status.rewards)
        assertFalse(status.checkedToday)
        assertEquals(3, status.todayDay)
        assertEquals(20, status.todayReward)
        assertEquals(2, status.streak)
        assertEquals(340, status.creditBalance)
        // 어제까지(1·2일차) 체크.
        assertEquals(2, status.claimedThrough)
    }

    @Test fun checkedTodayIncludesToday() {
        val status = AttendanceStatus.parse("""{"enabled":true,"rewards":[10,10,20,20,30,30,50],"checked_today":true,"today_day":7,"today_reward":50,"streak":7}""")!!
        assertEquals(7, status.claimedThrough)
        assertNull(status.creditBalance)
    }

    @Test fun brokenStreakStartsAtDayOne() {
        val status = AttendanceStatus.parse("""{"enabled":true,"rewards":[10,10,20,20,30,30,50],"checked_today":false,"today_day":1,"today_reward":10,"streak":0}""")!!
        assertEquals(0, status.claimedThrough)
    }

    @Test fun fillsMissingRewardsAndTodayReward() {
        val status = AttendanceStatus.parse("""{"enabled":true,"rewards":[5,6],"checked_today":false,"today_day":4,"streak":3}""")!!
        assertEquals(listOf(5, 6, 20, 20, 30, 30, 50), status.rewards)
        assertEquals(20, status.todayReward)
    }

    @Test fun disabledOrJunkHidesCard() {
        assertFalse(AttendanceStatus.parse("""{"enabled":false}""")!!.enabled)
        assertNull(AttendanceStatus.parse("""{"detail":"Not Found"}"""))
        assertNull(AttendanceStatus.parse("<html>"))
        assertNull(AttendanceStatus.parse(null))
    }

    @Test fun readsClaim() {
        val claim = AttendanceClaim.parse("""{"granted":20,"day":3,"streak":3,"checked_today":true,"already":false,"credit_balance":360}""")!!
        assertEquals(AttendanceClaim(granted = 20, day = 3, streak = 3, checkedToday = true, already = false, creditBalance = 360), claim)
    }

    @Test fun readsSecondClaimSameDay() {
        val claim = AttendanceClaim.parse("""{"granted":0,"day":3,"streak":3,"checked_today":true,"already":true,"credit_balance":360}""")!!
        assertTrue(claim.already)
        assertEquals(0, claim.granted)
        assertNull(AttendanceClaim.parse("""{"detail":{"code":"ATTENDANCE_DISABLED"}}"""))
    }
}

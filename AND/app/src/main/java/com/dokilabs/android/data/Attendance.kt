package com.dokilabs.android.data

import org.json.JSONObject

/*
 * MY 탭 출석 보상(2026-10-21 크레딧 계약 "추가 2").
 *
 * 하루 1회 출석하면 무상 크레딧을 받는다. 7일 보상은 서버 설정(`promo.attendance.rewards`, 기본
 * [10,10,20,20,30,30,50])이고, 연속이 끊기면 1일차로 돌아간다. 하루 경계는 KST 0시 — 서버가 판정한다.
 * 여기는 응답을 읽는 순수 함수만 둔다(JVM 단위 테스트로 돈다).
 */

/** `GET /api/v1/members/me/attendance`. */
data class AttendanceStatus(
    val enabled: Boolean,
    /** 1~7일차 보상. 항상 7칸이다(서버가 덜 주면 기본값으로 채운다). */
    val rewards: List<Int>,
    val checkedToday: Boolean,
    /** 오늘이 몇 일차인가(1..7). 이미 받았으면 오늘 받은 일차. */
    val todayDay: Int,
    val todayReward: Int,
    val streak: Int,
    val creditBalance: Int?,
) {
    /** 체크 표시할 마지막 칸(1-based). 오늘 받았으면 오늘까지, 아니면 어제까지. 0 이면 없음. */
    val claimedThrough: Int get() = if (checkedToday) todayDay else todayDay - 1

    companion object {
        val DEFAULT_REWARDS = listOf(10, 10, 20, 20, 30, 30, 50)

        /** 모양이 틀리면 null — 화면은 카드를 숨긴다. */
        fun parse(body: String?): AttendanceStatus? {
            val row = body?.let { runCatching { JSONObject(it) }.getOrNull() } ?: return null
            if (!row.has("enabled")) return null
            val parsed = row.optJSONArray("rewards")?.let { list ->
                (0 until list.length()).map { list.optInt(it, -1) }
            }.orEmpty()
            val rewards = List(7) { index -> parsed.getOrNull(index)?.takeIf { it >= 0 } ?: DEFAULT_REWARDS[index] }
            val day = row.optInt("today_day", 1).coerceIn(1, 7)
            return AttendanceStatus(
                enabled = row.optBoolean("enabled", false),
                rewards = rewards,
                checkedToday = row.optBoolean("checked_today", false),
                todayDay = day,
                todayReward = if (row.has("today_reward") && !row.isNull("today_reward")) row.optInt("today_reward") else rewards[day - 1],
                streak = row.optInt("streak", 0).coerceAtLeast(0),
                creditBalance = row.intOrNull("credit_balance"),
            )
        }
    }
}

/** `POST /api/v1/members/me/attendance`. 같은 날 두 번째는 [already] true·[granted] 0. */
data class AttendanceClaim(
    val granted: Int,
    val day: Int,
    val streak: Int,
    val checkedToday: Boolean,
    val already: Boolean,
    val creditBalance: Int?,
) {
    companion object {
        fun parse(body: String?): AttendanceClaim? {
            val row = body?.let { runCatching { JSONObject(it) }.getOrNull() } ?: return null
            if (!row.has("granted") && !row.has("already")) return null
            return AttendanceClaim(
                granted = row.optInt("granted", 0).coerceAtLeast(0),
                day = row.optInt("day", 1).coerceIn(1, 7),
                streak = row.optInt("streak", 0).coerceAtLeast(0),
                checkedToday = row.optBoolean("checked_today", true),
                already = row.optBoolean("already", false),
                creditBalance = row.intOrNull("credit_balance"),
            )
        }
    }
}

private fun JSONObject.intOrNull(key: String): Int? = if (has(key) && !isNull(key)) optInt(key) else null

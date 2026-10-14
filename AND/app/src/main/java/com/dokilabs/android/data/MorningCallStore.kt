package com.dokilabs.android.data

import android.content.Context
import android.content.SharedPreferences

/**
 * 모닝콜 신청 상태. iOS `MorningCallStore` 대응.
 *
 * 서버에 예약·청구 API 가 생기기 전까지는 **기기에만** 둔다(iOS 도 같은 상태다).
 * 그래서 여기 저장된 것은 "이 폰에서 신청해 뒀다"는 표시일 뿐이고, 실제로 전화를
 * 거는 것은 서버가 붙는 날부터다. 화면 문구도 그 선을 넘지 않게 적는다.
 */
class MorningCallStore(context: Context) {
    private val prefs: SharedPreferences =
        context.getSharedPreferences("doki.morningCall", Context.MODE_PRIVATE)

    /** 신청했는가. */
    fun isOn(characterId: String): Boolean = prefs.contains(key(characterId))

    /** 분 단위 시각(0~1439). 신청 전이면 기본 7:00 (iOS 와 같은 값). */
    fun minuteOfDay(characterId: String): Int =
        prefs.getInt(key(characterId), DEFAULT_HOUR * 60 + DEFAULT_MINUTE)

    fun setSchedule(characterId: String, minuteOfDay: Int) {
        prefs.edit().putInt(key(characterId), minuteOfDay).apply()
    }

    fun clear(characterId: String) {
        prefs.edit().remove(key(characterId)).apply()
    }

    /** 여자친구에서 내려간 캐릭터의 신청은 걷어낸다(iOS prune). */
    fun prune(keeping: Set<String>) {
        val stale = prefs.all.keys.filter { it.startsWith(PREFIX) && it.removePrefix(PREFIX) !in keeping }
        if (stale.isEmpty()) return
        prefs.edit().apply { stale.forEach { remove(it) } }.apply()
    }

    private fun key(characterId: String) = "$PREFIX$characterId"

    companion object {
        private const val PREFIX = "call."
        const val DEFAULT_HOUR = 7
        const val DEFAULT_MINUTE = 0

        /** "오전 7:00" 처럼 읽히게. */
        fun label(minuteOfDay: Int): String {
            val h = minuteOfDay / 60
            val m = minuteOfDay % 60
            val am = h < 12
            val h12 = when {
                h % 12 == 0 -> 12
                else -> h % 12
            }
            return when (LocaleStore.language()) {
                "ko" -> "${if (am) "오전" else "오후"} $h12:%02d".format(m)
                "ja" -> "${if (am) "午前" else "午後"}$h12:%02d".format(m)
                "hi" -> "$h12:%02d ${if (am) "पूर्वाह्न" else "अपराह्न"}".format(m)
                "es" -> "$h12:%02d ${if (am) "a. m." else "p. m."}".format(m)
                else -> "$h12:%02d ${if (am) "AM" else "PM"}".format(m)
            }
        }
    }
}

package com.dokilabs.android.data

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/**
 * 캐릭터 한 명의 모닝콜 예약. iOS `MorningCallSchedule` 대응.
 *
 * 요일 번호는 서버와 같다 — 0 = 월요일 … 6 = 일요일. 서버(`weekdays_mask`)가 빈 요일을
 * 받지 않으므로 여기서도 비지 않게 만든다.
 */
data class MorningCallSchedule(val minuteOfDay: Int, val weekdays: Set<Int> = EVERY_DAY) {
    init {
        require(minuteOfDay in 0..1439) { "minuteOfDay out of range" }
        require(weekdays.isNotEmpty() && weekdays.all { it in 0..6 }) { "weekdays must be 0..6 and non-empty" }
    }

    /** "평일 오전 7:00". */
    val summary: String get() = "${weekdaysLabel(weekdays)} ${MorningCallStore.label(minuteOfDay)}"

    /** 요일 하나를 켜고 끈다. 마지막 남은 요일은 끄지 않는다. */
    fun toggling(day: Int): MorningCallSchedule = when {
        day !in 0..6 -> this
        day in weekdays && weekdays.size == 1 -> this
        day in weekdays -> copy(weekdays = weekdays - day)
        else -> copy(weekdays = weekdays + day)
    }

    companion object {
        val EVERY_DAY: Set<Int> = (0..6).toSet()
        /** 화면에 보이는 요일 글자. 앱 언어가 바뀌면 다시 읽는다. */
        val SYMBOLS: List<String> get() = when (LocaleStore.language()) {
            "ko" -> listOf("월", "화", "수", "목", "금", "토", "일")
            "ja" -> listOf("月", "火", "水", "木", "金", "土", "日")
            "hi" -> listOf("सोम", "मंगल", "बुध", "गुरु", "शुक्र", "शनि", "रवि")
            "es" -> listOf("L", "M", "X", "J", "V", "S", "D")
            else -> listOf("M", "T", "W", "T", "F", "S", "S")
        }
        val DEFAULT = MorningCallSchedule(MorningCallStore.DEFAULT_HOUR * 60 + MorningCallStore.DEFAULT_MINUTE)

        fun weekdaysLabel(days: Set<Int>): String {
            val valid = days.filter { it in 0..6 }.toSortedSet()
            return when {
                valid.size == 7 -> LocaleStore.text("매일", "Every day")
                valid == (0..4).toSortedSet() -> LocaleStore.text("평일", "Weekdays")
                valid == sortedSetOf(5, 6) -> LocaleStore.text("주말", "Weekends")
                else -> {
                    val names = if (LocaleStore.language() == "en") listOf("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")
                    else if (LocaleStore.language() == "es") listOf("lun", "mar", "mié", "jue", "vie", "sáb", "dom")
                    else SYMBOLS
                    valid.joinToString("·") { names[it] }
                }
            }
        }

        /** 서버 응답 한 줄(`/me/morning-calls` 의 schedules 원소)을 읽는다. 요일이 없거나 비면 매일. */
        fun fromJson(row: JSONObject): MorningCallSchedule {
            val days = row.optJSONArray("weekdays")?.let { array ->
                (0 until array.length()).map { array.getInt(it) }.filter { it in 0..6 }.toSet()
            }.orEmpty()
            return MorningCallSchedule(row.getInt("hour") * 60 + row.getInt("minute"), days.ifEmpty { EVERY_DAY })
        }

        fun weekdaysJson(days: Set<Int>): JSONArray = JSONArray(days.sorted())
    }
}

/**
 * 모닝콜 수신 화면 배경. iOS `MorningCallBackground` 대응.
 *
 * 사용자가 앨범에서 고른 사진을 **이 기기에만** 저장한다. 서버로 개인 사진을 보낼 이유가 없고,
 * 배경은 이 폰에서 전화가 울릴 때만 쓰인다. 계정이 바뀌면 남의 사진이 보이지 않도록
 * 회원 id(JWT sub) 별 폴더에 둔다.
 */
object MorningCallBackground {
    /** 긴 변 기준 최대 픽셀. 수신 화면이 뜰 때 디코딩이 늦지 않게 줄여 둔다. */
    const val MAX_PIXEL = 1600

    fun file(context: Context, characterId: String, member: String?): File? {
        if (member.isNullOrBlank() || member.any { !it.isLetterOrDigit() }) return null
        val id = characterId.toLongOrNull()?.takeIf { it > 0 } ?: return null
        return File(context.filesDir, "morning_call_backgrounds/$member/$id.jpg")
    }

    fun exists(context: Context, characterId: String, member: String?): Boolean =
        file(context, characterId, member)?.exists() == true

    fun load(context: Context, characterId: String, member: String?): Bitmap? {
        val target = file(context, characterId, member)?.takeIf { it.exists() } ?: return null
        return BitmapFactory.decodeFile(target.path)
    }

    /** 고른 사진을 줄여 JPEG 로 저장한다. 이미지가 아니면 false. */
    fun save(context: Context, source: Uri, characterId: String, member: String?): Boolean {
        val target = file(context, characterId, member) ?: return false
        return runCatching {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            context.contentResolver.openInputStream(source)?.use { BitmapFactory.decodeStream(it, null, bounds) }
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return false
            val options = BitmapFactory.Options().apply { inSampleSize = sampleSize(bounds.outWidth, bounds.outHeight) }
            val decoded = context.contentResolver.openInputStream(source)?.use { BitmapFactory.decodeStream(it, null, options) }
                ?: return false
            target.parentFile?.mkdirs()
            val temp = File(target.parentFile, "${target.name}.tmp")
            temp.outputStream().use { decoded.compress(Bitmap.CompressFormat.JPEG, 82, it) }
            decoded.recycle()
            temp.renameTo(target)
        }.getOrDefault(false)
    }

    fun remove(context: Context, characterId: String, member: String?) {
        file(context, characterId, member)?.delete()
    }

    /** 긴 변이 [MAX_PIXEL] 의 두 배 아래가 될 때까지 2의 거듭제곱으로 줄인다. */
    fun sampleSize(width: Int, height: Int): Int {
        var size = 1
        while (maxOf(width, height) / (size * 2) >= MAX_PIXEL) size *= 2
        return size
    }

    /** 회원 토큰의 sub. 서버(api/deps.py)가 회원 id 를 여기에 담는다. 읽지 못하면 null. */
    fun memberKey(token: String?): String? = runCatching {
        val part = token?.split('.')?.getOrNull(1) ?: return null
        val json = String(java.util.Base64.getUrlDecoder().decode(part.padEnd((part.length + 3) / 4 * 4, '=')))
        JSONObject(json).opt("sub")?.toString()?.takeIf { it.isNotBlank() && it.all(Char::isLetterOrDigit) }
    }.getOrNull()
}

/** 모닝콜이 울리는 동안의 진동. 받거나 거절하거나 만료될 때까지 되풀이한다. */
object MorningCallRinging {
    /** 대기 0ms → 0.8초 진동 → 0.6초 쉼. 전화 벨처럼 끊기지 않고 이어진다. */
    val PATTERN = longArrayOf(0, 800, 600)
    /** [android.os.VibrationEffect.createWaveform] 의 repeat 인덱스. 0 이면 처음부터 무한 반복. */
    const val REPEAT_FROM = 0
}

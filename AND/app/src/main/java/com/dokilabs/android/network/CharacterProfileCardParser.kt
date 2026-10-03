package com.dokilabs.android.network

import com.dokilabs.android.data.DokiProfileCard
import com.dokilabs.android.data.DokiTmiItem
import org.json.JSONObject

/**
 * 캐릭터 프로필 응답에서 프로필 카드 필드를 읽는다.
 *
 * 구버전 서버는 새 키를 아예 안 보내므로 전부 없어도 되는 값으로 읽는다.
 * Android 의존이 없는 순수 함수라 JVM 단위 테스트에서 그대로 돈다.
 */
internal fun parseProfileCard(json: JSONObject): DokiProfileCard {
    val rows = json.optJSONArray("tmi_items")
    val tmiItems = if (rows == null) emptyList() else (0 until rows.length()).mapNotNull { index ->
        val row = rows.optJSONObject(index) ?: return@mapNotNull null
        val locked = row.optBoolean("locked", false)
        // 잠긴 항목은 서버가 본문을 주지 않는다. 혹시 딸려 와도 보여 주지 않는다.
        val text = if (locked) null else row.cardString("text")
        if (!locked && text == null) return@mapNotNull null
        DokiTmiItem(
            text = text,
            revealStage = row.optInt("reveal_stage", 1).coerceAtLeast(1),
            locked = locked,
        )
    }
    return DokiProfileCard(
        mbti = json.cardString("mbti"),
        height = json.cardString("height"),
        hobby = json.cardString("hobby"),
        likes = json.cardString("likes"),
        favoriteFoods = json.cardString("favorite_foods"),
        favoriteDrink = json.cardString("favorite_drink"),
        dislikes = json.cardString("dislikes"),
        idealDate = json.cardString("ideal_date"),
        everydayHabit = json.cardString("everyday_habit"),
        tmi = json.cardString("tmi"),
        tmiItems = tmiItems,
        contentLocale = json.cardString("content_locale"),
    )
}

private fun JSONObject.cardString(name: String): String? =
    if (isNull(name)) null else optString(name).trim().takeIf { it.isNotEmpty() && it != "null" }

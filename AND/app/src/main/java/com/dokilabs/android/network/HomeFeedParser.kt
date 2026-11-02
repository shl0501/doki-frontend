package com.dokilabs.android.network

import com.dokilabs.android.data.CharacterCategories
import com.dokilabs.android.data.CharacterCategory
import com.dokilabs.android.data.HomeBanner
import com.dokilabs.android.data.HomeBannerLink
import org.json.JSONObject

/*
 * 홈 탭 응답 읽기. 서버(api-svc)를 앱과 나란히 만드는 중이라 키가 빠지거나 null 이어도
 * 깨지지 않게 읽는다. Android 의존이 없어 JVM 단위 테스트로 그대로 돈다.
 */

private fun JSONObject.homeString(name: String): String? =
    if (!has(name) || isNull(name)) null else optString(name).trim().takeIf { it.isNotEmpty() && it != "null" }

/** `GET /api/v1/home/banners` → 배너 목록. 제목이 없는 줄은 그릴 게 없어 버린다. */
internal fun parseHomeBanners(json: JSONObject): List<HomeBanner> {
    val rows = json.optJSONArray("banners") ?: return emptyList()
    return (0 until rows.length()).mapNotNull { index ->
        val row = rows.optJSONObject(index) ?: return@mapNotNull null
        val title = row.homeString("title") ?: return@mapNotNull null
        val link = row.optJSONObject("link")?.let { link ->
            HomeBannerLink(
                type = link.homeString("type")?.lowercase() ?: "none",
                value = link.homeString("value"),
            )
        } ?: HomeBannerLink.NONE
        HomeBanner(
            id = row.optInt("id", index),
            badge = row.homeString("badge"),
            title = title,
            subtitle = row.homeString("subtitle"),
            imageUrl = row.homeString("image_url"),
            link = link,
        )
    }
}

/**
 * `GET /api/v1/characters/categories` → 칩 줄. key·label 이 빈 칩은 버린다.
 * '전체' 글자가 없으면 [fallbackAllLabel] (앱이 고른 언어의 '전체').
 */
internal fun parseCharacterCategories(json: JSONObject, fallbackAllLabel: String): CharacterCategories {
    val rows = json.optJSONArray("categories")
    val categories = if (rows == null) emptyList() else (0 until rows.length()).mapNotNull { index ->
        val row = rows.optJSONObject(index) ?: return@mapNotNull null
        val key = row.homeString("key") ?: return@mapNotNull null
        val label = row.homeString("label") ?: return@mapNotNull null
        CharacterCategory(key, label)
    }.distinctBy { it.key }
    return CharacterCategories(
        allLabel = json.homeString("all_label") ?: fallbackAllLabel,
        categories = categories,
    )
}

/** 캐릭터 목록 카드의 홈 전용 칸. 옛 서버는 보내지 않는다. */
internal fun parseHomeCardExtras(json: JSONObject): Pair<String?, String?> =
    json.homeString("tagline") to json.homeString("badge")

/** 인기순 카드의 순위·변동(`rank`, `rank_change`). 없거나 1 미만 순위는 null. */
internal fun parseHomeRank(json: JSONObject): Pair<Int?, Int?> {
    val rank = if (json.has("rank") && !json.isNull("rank")) json.optInt("rank", 0).takeIf { it >= 1 } else null
    val change = if (rank != null && json.has("rank_change") && !json.isNull("rank_change")) json.optInt("rank_change") else null
    return rank to change
}

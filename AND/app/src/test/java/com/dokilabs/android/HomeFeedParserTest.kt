package com.dokilabs.android

import com.dokilabs.android.data.CharacterCategory
import com.dokilabs.android.data.HomeBannerLink
import com.dokilabs.android.data.RemoteConfigValues
import com.dokilabs.android.network.parseCharacterCategories
import com.dokilabs.android.network.parseHomeBanners
import com.dokilabs.android.network.parseHomeCardExtras
import com.dokilabs.android.network.parseHomeRank
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** 홈 탭 응답 읽기. 서버가 키를 빼거나 null 을 보내도 깨지지 않아야 한다. */
class HomeFeedParserTest {

    @Test
    fun `홈 스위치는 없거나 틀리면 꺼짐이다`() {
        assertFalse(RemoteConfigValues().androidHomeEnabled)
        assertFalse(RemoteConfigValues(mapOf("android.home_enabled" to "yes")).androidHomeEnabled)
        assertFalse(RemoteConfigValues(mapOf("android.home_enabled" to "false")).androidHomeEnabled)
        assertTrue(RemoteConfigValues(mapOf("android.home_enabled" to "true")).androidHomeEnabled)
    }

    @Test
    fun `배너는 null 칸을 비우고 제목 없는 줄은 버린다`() {
        val banners = parseHomeBanners(JSONObject(
            """{"banners":[
                {"id":1,"badge":"새 캐릭터","title":"남규리가 왔어요","subtitle":"24세 · 아이돌",
                 "image_url":"https://x/a.jpg","link":{"type":"character","value":"9"}},
                {"id":2,"badge":null,"title":"숏츠","subtitle":null,"image_url":null,"link":{"type":"SHORTS","value":null}},
                {"id":3,"title":"링크 없음"},
                {"id":4,"title":null},
                {"id":5,"title":"  "}
            ]}""",
        ))
        assertEquals(listOf(1, 2, 3), banners.map { it.id })
        assertEquals(HomeBannerLink("character", "9"), banners[0].link)
        assertNull(banners[1].badge)
        assertNull(banners[1].subtitle)
        assertNull(banners[1].imageUrl)
        assertEquals(HomeBannerLink("shorts", null), banners[1].link)
        assertEquals(HomeBannerLink.NONE, banners[2].link)
        assertTrue(parseHomeBanners(JSONObject("{}")).isEmpty())
    }

    @Test
    fun `칩 줄은 빈 칩을 버리고 전체 글자가 없으면 앱 글자를 쓴다`() {
        val parsed = parseCharacterCategories(JSONObject(
            """{"all_label":"전체","categories":[{"key":"male","label":"남자"},{"key":"","label":"빈"},
                {"key":"anime","label":null},{"key":"male","label":"중복"}]}""",
        ), fallbackAllLabel = "All")
        assertEquals("전체", parsed.allLabel)
        assertEquals(listOf(CharacterCategory("male", "남자")), parsed.categories)

        val empty = parseCharacterCategories(JSONObject("""{"all_label":null}"""), fallbackAllLabel = "All")
        assertEquals("All", empty.allLabel)
        assertTrue(empty.categories.isEmpty())
    }

    @Test
    fun `목록 카드의 홈 칸은 없거나 null 이면 null 이다`() {
        assertEquals("한 줄" to "NEW", parseHomeCardExtras(JSONObject("""{"tagline":"한 줄","badge":"NEW"}""")))
        assertEquals(null to null, parseHomeCardExtras(JSONObject("""{"tagline":null}""")))
    }

    @Test
    fun `순위는 1 이상만 받고 변동은 순위가 있을 때만 읽는다`() {
        assertEquals(1 to 2, parseHomeRank(JSONObject("""{"rank":1,"rank_change":2}""")))
        assertEquals(3 to -1, parseHomeRank(JSONObject("""{"rank":3,"rank_change":-1}""")))
        assertEquals(4 to 0, parseHomeRank(JSONObject("""{"rank":4,"rank_change":0}""")))
        assertEquals(2 to null, parseHomeRank(JSONObject("""{"rank":2,"rank_change":null}""")))
        assertEquals(null to null, parseHomeRank(JSONObject("""{"rank":null,"rank_change":3}""")))
        assertEquals(null to null, parseHomeRank(JSONObject("""{"rank":0}""")))
        assertEquals(null to null, parseHomeRank(JSONObject("""{}""")))
    }
}

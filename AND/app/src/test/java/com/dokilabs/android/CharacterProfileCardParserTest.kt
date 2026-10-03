package com.dokilabs.android

import com.dokilabs.android.data.DokiProfileCard
import com.dokilabs.android.data.DokiTmiItem
import com.dokilabs.android.network.parseProfileCard
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class CharacterProfileCardParserTest {
    @Test fun payloadWithoutNewKeysParsesToDefaults() {
        val card = parseProfileCard(
            JSONObject("""{"id": 7, "name": "채린", "description": "소개", "age": "21", "job": "대학생"}"""),
        )
        assertEquals(DokiProfileCard(), card)
        assertTrue(card.isEmpty)
        assertTrue(card.displayTmiItems.isEmpty())
        assertNull(card.displayHeight)
    }

    @Test fun legacyFieldsAndExplicitNullsAreHandled() {
        val card = parseProfileCard(
            JSONObject(
                """{"height": 163, "hobby": "사진 찍기", "likes": "고양이", "tmi": "왼손잡이",
                    "mbti": null, "favorite_foods": "  ", "tmi_items": null}""",
            ),
        )
        assertEquals("163", card.height)
        assertEquals("163cm", card.displayHeight)
        assertEquals("사진 찍기", card.hobby)
        assertEquals("고양이", card.likes)
        assertNull(card.mbti)
        assertNull(card.favoriteFoods)
        assertFalse(card.isEmpty)
        // tmi_items 가 없으면 예전 tmi 한 줄이 열린 항목으로 나온다.
        assertEquals(listOf(DokiTmiItem("왼손잡이", 0, false)), card.displayTmiItems)
    }

    @Test fun fullPayloadIncludingLockedTmiItem() {
        val card = parseProfileCard(
            JSONObject(
                """{
                    "mbti": "ENFJ",
                    "height": "163cm",
                    "job": "대학생",
                    "hobby": "사진 찍기",
                    "likes": "고양이",
                    "favorite_foods": "학교 앞 떡볶이, 청포도 젤리, 계란 샌드위치",
                    "favorite_drink": "아이스 바닐라 라떼",
                    "dislikes": "벌레, 매운 음식",
                    "ideal_date": "한강 산책",
                    "everyday_habit": "자기 전 일기 쓰기",
                    "tmi": "왼손잡이",
                    "tmi_items": [
                        {"text": "왼손잡이예요", "reveal_stage": 1, "locked": false},
                        {"text": null, "reveal_stage": 2, "locked": true},
                        {"reveal_stage": 3, "locked": true},
                        {"text": "", "reveal_stage": 1, "locked": false}
                    ],
                    "content_locale": "ko"
                }""",
            ),
        )
        assertEquals("ENFJ", card.mbti)
        assertEquals("163cm", card.displayHeight)
        assertEquals("학교 앞 떡볶이, 청포도 젤리, 계란 샌드위치", card.favoriteFoods)
        assertEquals("아이스 바닐라 라떼", card.favoriteDrink)
        assertEquals("벌레, 매운 음식", card.dislikes)
        assertEquals("한강 산책", card.idealDate)
        assertEquals("자기 전 일기 쓰기", card.everydayHabit)
        assertEquals("ko", card.contentLocale)
        // 본문 없는 열린 항목은 버리고, 잠긴 항목은 text 없이 남긴다.
        assertEquals(
            listOf(
                DokiTmiItem("왼손잡이예요", 1, false),
                DokiTmiItem(null, 2, true),
                DokiTmiItem(null, 3, true),
            ),
            card.tmiItems,
        )
        // tmi_items 가 있으면 예전 tmi 는 쓰지 않는다.
        assertEquals(card.tmiItems, card.displayTmiItems)
    }
}

package com.dokilabs.android

import com.dokilabs.android.data.LocaleStore
import com.dokilabs.android.data.RemoteConfig
import com.dokilabs.android.data.RemoteConfigValues
import com.dokilabs.android.data.parseUiCopy
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** 화면 문구표(`ui.copy`): 서버 문구가 있으면 그것, 없거나 틀리면 앱 번역. */
class UiCopyTest {
    @After
    fun reset() = RemoteConfig.setForTest(RemoteConfigValues())

    @Test
    fun `서버 문구가 있으면 그 언어 것을 쓰고 없으면 앱 번역`() {
        RemoteConfig.setForTest(RemoteConfigValues(mapOf(
            "ui.copy" to """{"넘겨보며 찾기": {"ko": "둘러보기", "ja": "見てみる"}}""",
        )))
        assertEquals("둘러보기", LocaleStore.text("ko-KR", "넘겨보며 찾기", "Swipe to discover"))
        assertEquals("見てみる", LocaleStore.text("ja-JP", "넘겨보며 찾기", "Swipe to discover"))
        // 영어 줄이 없으면 앱의 영어
        assertEquals("Swipe to discover", LocaleStore.text("en-US", "넘겨보며 찾기", "Swipe to discover"))
        // 표에 없는 원문은 앱 그대로
        assertEquals("캐릭터", LocaleStore.text("ko-KR", "캐릭터", "Characters"))
    }

    @Test
    fun `표가 없거나 깨졌으면 앱 문구 그대로`() {
        for (raw in listOf(null, "", "not json", "[]", """{"홈": "Home"}""")) {
            RemoteConfig.setForTest(RemoteConfigValues(raw?.let { mapOf("ui.copy" to it) } ?: emptyMap()))
            assertEquals(raw, "홈", LocaleStore.text("ko-KR", "홈", "Home"))
            assertEquals(raw, "Home", LocaleStore.text("en-US", "홈", "Home"))
        }
    }

    @Test
    fun `틀린 줄과 빈 글자만 버리고 나머지는 읽는다`() {
        val table = parseUiCopy("""{"홈": {"en": "Start", "ja": "", "es": null}, "": {"en": "x"}, "숏츠": 3, "캐릭터": {}}""")
        assertEquals(mapOf("홈" to mapOf("en" to "Start")), table)
        assertNull(parseUiCopy("""{"홈": {"en": "   "}}""")["홈"])
    }
}

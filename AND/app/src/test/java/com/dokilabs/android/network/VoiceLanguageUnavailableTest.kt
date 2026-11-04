package com.dokilabs.android.network

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class VoiceLanguageUnavailableTest {
    @Test
    fun readsLocaleAndAvailableFromServer409() {
        val raw = """HTTP 409: {"detail":{"code":"VOICE_LANGUAGE_NOT_AVAILABLE","retryable":false,"locale":"hi","available":["ko"]}}"""
        assertEquals(CallStartResult.VoiceLanguageUnavailable("hi", listOf("ko")), voiceLanguageUnavailableFrom(raw))
    }

    @Test
    fun otherConflictsAreNotLanguageProblems() {
        assertNull(voiceLanguageUnavailableFrom("""HTTP 409: {"detail":"아직 통화를 준비 중인 캐릭터입니다."}"""))
        assertNull(voiceLanguageUnavailableFrom("""HTTP 403: {"detail":{"code":"VOICE_LANGUAGE_NOT_AVAILABLE"}}"""))
        assertNull(voiceLanguageUnavailableFrom(null))
    }

    // 연결 전 판정(상세 `call_locales`). 웹 callVoiceLanguage.test.js 와 같은 경우들이다.
    @Test
    fun blocksBeforeCallWhenAppLanguageIsMissing() {
        assertEquals(
            CallStartResult.VoiceLanguageUnavailable("es", listOf("ko", "ja")),
            callLanguageBlockOf(listOf("ko", "ja"), "es-ES"),
        )
    }

    @Test
    fun letsCallThroughWhenAppLanguageIsListed() {
        assertNull(callLanguageBlockOf(listOf("ko", "es"), "es-ES"))
    }

    // 서버 목록은 콘텐츠 코드라 광둥어는 "yue" 다. 앞 두 글자("zh")로 자르면 늘 막혔다.
    @Test
    fun cantoneseMatchesTheYueContentCode() {
        assertNull(callLanguageBlockOf(listOf("ko", "yue"), "zh-HK"))
        assertEquals(
            CallStartResult.VoiceLanguageUnavailable("yue", listOf("ko")),
            callLanguageBlockOf(listOf("ko"), "zh-HK"),
        )
    }

    @Test
    fun emptyListBlocksEveryLanguage() {
        assertEquals(CallStartResult.VoiceLanguageUnavailable("ko", emptyList()), callLanguageBlockOf(emptyList(), "ko-KR"))
    }

    @Test
    fun missingListNeverBlocks() {
        // 구버전 서버·언어로 막지 않는 캐릭터. 409 는 통화 화면이 그대로 받는다.
        assertNull(callLanguageBlockOf(null, "es-ES"))
    }
}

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
}

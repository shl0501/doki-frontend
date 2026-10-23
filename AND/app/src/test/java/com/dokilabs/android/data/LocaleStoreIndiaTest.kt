package com.dokilabs.android.data

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LocaleStoreIndiaTest {
    @Test
    fun asksOnlyIndianEnglishPhonesThatHaveNotChosen() {
        assertTrue(LocaleStore.shouldAskIndiaLanguage(null, false, "en", listOf("IN", "", "")))
        // 지역은 미국으로 둬도 SIM 이 인도면 묻는다.
        assertTrue(LocaleStore.shouldAskIndiaLanguage(null, false, "en", listOf("US", "in", "")))
        assertFalse(LocaleStore.shouldAskIndiaLanguage(null, false, "hi", listOf("IN", "in", "in")))
        assertFalse(LocaleStore.shouldAskIndiaLanguage("en-US", false, "en", listOf("IN", "", "")))
        assertFalse(LocaleStore.shouldAskIndiaLanguage(null, true, "en", listOf("IN", "", "")))
        assertFalse(LocaleStore.shouldAskIndiaLanguage(null, false, "en", listOf("KR", "kr", "")))
    }
}

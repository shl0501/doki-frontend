package com.dokilabs.android.data

import java.util.Locale
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class LocaleStoreCantoneseTest {
    private val withCantonese = RemoteConfigValues(mapOf("app.locales" to """[
        {"tag":"ko-KR","label":"한국어","content_locale":"ko","device":["ko"]},
        {"tag":"en-US","label":"English","content_locale":"en","device":["en"]},
        {"tag":"zh-HK","label":"廣東話","content_locale":"yue","device":["zh-HK","zh-MO","yue"]}
    ]"""))

    @After fun reset() {
        RemoteConfig.setForTest(RemoteConfigValues())
        LocaleStore.clearSelectionForTest()
    }

    @Test
    fun hongKongPhonesStartInCantoneseOnlyWhenTheServerOffersIt() {
        // 서버 목록을 못 받았을 때는 콘텐츠가 다 갖춰진 다섯 언어만 보인다.
        assertEquals(listOf("ko-KR", "en-US", "ja-JP", "hi-IN", "es-ES"), LocaleStore.options().map { it.tag })
        assertEquals("en-US", LocaleStore.tagFor(Locale.forLanguageTag("zh-HK")))

        RemoteConfig.setForTest(withCantonese)
        assertEquals(listOf("ko-KR", "en-US", "zh-HK"), LocaleStore.options().map { it.tag })
        assertEquals("zh-HK", LocaleStore.tagFor(Locale.forLanguageTag("zh-HK")))
        assertEquals("zh-HK", LocaleStore.tagFor(Locale.forLanguageTag("zh-Hant-HK")))
        assertEquals("zh-HK", LocaleStore.tagFor(Locale.forLanguageTag("zh-MO")))
        assertEquals("zh-HK", LocaleStore.tagFor(Locale.forLanguageTag("yue")))
        // 대만·본토는 보통화를 쓴다. 광둥어 구어 대신 영어로 둔다.
        assertEquals("en-US", LocaleStore.tagFor(Locale.forLanguageTag("zh-TW")))
        assertEquals("en-US", LocaleStore.tagFor(Locale.forLanguageTag("zh-CN")))
        assertEquals("ko-KR", LocaleStore.tagFor(Locale.KOREA))
        // 서버 목록에 없는 언어는 폰 언어로 고르지 않는다.
        assertEquals("en-US", LocaleStore.tagFor(Locale.JAPAN))
    }

    @Test
    fun cantoneseUsesTheServerContentCodeAndStaysSupportedWhenHidden() {
        assertTrue(LocaleStore.isSupported("zh-HK"))
        assertEquals("yue", contentLocaleFor("zh-HK"))
        assertEquals("yue", LocaleStore.languageOf("zh-HK"))
        assertEquals("ja", LocaleStore.languageOf("ja-JP"))
        assertEquals("廣東話", LocaleStore.labelOf("zh-HK"))
        assertEquals("English", LocaleStore.labelOf("fr-FR"))
    }

    @Test
    fun aLanguageTheServerOpensNeedsNoAppRelease() {
        assertFalse(LocaleStore.isSupported("fr-FR"))
        assertNull(contentLocaleFor("fr-FR"))
        RemoteConfig.setForTest(RemoteConfigValues(mapOf("app.locales" to
            """[{"tag":"fr-FR","label":"Français","content_locale":"fr","device":["fr"]}]""")))
        assertTrue(LocaleStore.isSupported("fr-FR"))
        assertEquals("fr", contentLocaleFor("fr-FR"))
        assertEquals("fr", LocaleStore.languageOf("fr-FR"))
        assertEquals("Français", LocaleStore.labelOf("fr-FR"))
        assertEquals("fr-FR", LocaleStore.tagFor(Locale.FRANCE))
    }

    @Test
    fun brokenServerListFallsBackToTheBuiltInLanguages() {
        RemoteConfig.setForTest(RemoteConfigValues(mapOf("app.locales" to "[{\"tag\":\"\"}]")))
        assertEquals(LocaleStore.DEFAULT_OPTIONS, LocaleStore.options())
    }

    @Test
    fun requestLanguageFollowsTheAppChoiceAfterAndroidResetsTheDefaultLocale() {
        val previous = Locale.getDefault()
        try {
            LocaleStore.select("en-US")
            // 다크 모드·회전 같은 설정 변경 뒤 안드로이드가 기본 로캘을 폰 언어로 되돌린다.
            Locale.setDefault(Locale.KOREA)
            assertEquals("en-US", LocaleStore.current())
            assertEquals("en", LocaleStore.language())

            LocaleStore.select("zh-HK")
            Locale.setDefault(Locale.KOREA)
            assertEquals("zh-HK", LocaleStore.current())
            assertEquals("yue", LocaleStore.language())
        } finally {
            Locale.setDefault(previous)
        }
    }

    @Test
    fun termsShowTheRequestedLanguageOrTheEnglishStandIn() {
        assertTrue(acceptsTermsLocale("zh-HK", "zh-HK"))
        assertTrue(acceptsTermsLocale("zh-HK", "en-US"))
        assertTrue(acceptsTermsLocale("ja-JP", "ja-JP"))
        // 한국어 폴백은 다른 언어 사용자에게 보여 주지 않는다.
        assertFalse(acceptsTermsLocale("zh-HK", "ko-KR"))
        assertFalse(acceptsTermsLocale("ko-KR", "en-US"))
        assertTrue(acceptsTermsLocale("ko-KR", "ko-KR"))
    }

    @Test
    fun businessInfoComesFromTheServerPerLanguage() {
        val config = RemoteConfigValues(mapOf("company_info.localized" to
            """{"ko":"상호: 도키랩스","en":"Business name: 도키랩스","yue":"公司名稱: 도키랩스"}"""))
        assertEquals("公司名稱: 도키랩스", config.companyInfo(LocaleStore.languageOf("zh-HK")))
        assertEquals("Business name: 도키랩스", config.companyInfo("en"))
        assertNull(config.companyInfo("ja"))
        assertNull(RemoteConfigValues(mapOf("company_info.localized" to "not json")).companyInfo("en"))
    }
}

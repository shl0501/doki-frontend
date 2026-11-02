package com.dokilabs.android.data

import android.content.Context
import android.content.ContextWrapper
import android.content.res.Configuration
import java.util.Locale
import androidx.compose.runtime.mutableStateOf

/** 앱 언어 선택값. 번역 리소스 전환과 다음 실행 시 복원에 사용한다. */
object LocaleStore {
    private val selectedLanguage = mutableStateOf(Locale.getDefault().language)
    private const val PREFS = "dokilabs.preferences"
    private const val KEY = "preferred_locale"

    fun get(context: Context): String {
        val saved = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, null)
        if (saved == "ko-KR" || saved == "en-US" || saved == "ja-JP" || saved == "hi-IN" || saved == "es-ES") return saved
        return when (Locale.getDefault().language) {
            "ko" -> "ko-KR"
            "ja" -> "ja-JP"
            "hi" -> "hi-IN"
            "es" -> "es-ES"
            else -> "en-US"
        }
    }

    private const val INDIA_ASKED = "india_language_asked"

    /**
     * 인도 첫 실행에 힌디어·영어를 한 번 묻는가(2026-10-24). 인도 폰은 대개 영어로 설정돼 있어
     * 힌디어로 대화하고 싶은 사람도 영어 앱을 보게 된다. 언어를 이미 골랐거나, 폰이 힌디어거나,
     * 한 번 물었으면 묻지 않는다.
     */
    fun asksIndiaLanguage(context: Context): Boolean {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val system = android.content.res.Resources.getSystem().configuration.locales[0]
        val telephony = context.getSystemService(Context.TELEPHONY_SERVICE) as? android.telephony.TelephonyManager
        return shouldAskIndiaLanguage(
            saved = prefs.getString(KEY, null),
            asked = prefs.getBoolean(INDIA_ASKED, false),
            systemLanguage = system.language,
            countries = listOf(system.country, telephony?.simCountryIso.orEmpty(), telephony?.networkCountryIso.orEmpty()),
        )
    }

    fun markIndiaLanguageAsked(context: Context) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(INDIA_ASKED, true).apply()
    }

    fun shouldAskIndiaLanguage(saved: String?, asked: Boolean, systemLanguage: String, countries: List<String>): Boolean =
        saved == null && !asked && systemLanguage != "hi" && countries.any { it.equals("IN", ignoreCase = true) }

    fun set(context: Context, locale: String) {
        if (locale == "ko-KR" || locale == "en-US" || locale == "ja-JP" || locale == "hi-IN" || locale == "es-ES") {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY, locale).apply()
            Locale.setDefault(Locale.forLanguageTag(locale))
            selectedLanguage.value = Locale.forLanguageTag(locale).language
        }
    }

    fun wrap(context: Context): ContextWrapper {
        val tag = get(context)
        val locale = Locale.forLanguageTag(tag)
        Locale.setDefault(locale)
        selectedLanguage.value = locale.language
        val config = Configuration(context.resources.configuration)
        config.setLocale(locale)
        config.setLocales(android.os.LocaleList(locale))
        return ContextWrapper(context.createConfigurationContext(config))
    }

    /** 지금 앱 언어의 두 글자 코드("ko"·"en"·"ja"·"hi"·"es"). Compose 가 읽으면 언어가 바뀔 때 다시 그린다. */
    fun language(): String = selectedLanguage.value

    /**
     * 화면 글자. 서버 문구표(`ui.copy`, [RemoteConfig])에 [korean] 원문이 있으면 그 언어 문구를 먼저 쓴다 —
     * 문구를 심사 없이 바꾸려는 것이다. 없으면 앱 번역.
     */
    fun text(korean: String, english: String): String =
        RemoteConfig.current.copy(korean, selectedLanguage.value) ?: bundledText(korean, english)

    private fun bundledText(korean: String, english: String): String = when (selectedLanguage.value) {
        "ko" -> korean
        "ja" -> JapaneseTranslations.values[korean] ?: english
        "hi" -> HindiTranslations.values[korean] ?: english
        "es" -> SpanishTranslations.values[korean] ?: english
        else -> english
    }

    fun text(locale: String, korean: String, english: String): String =
        RemoteConfig.current.copy(korean, locale.substringBefore('-')) ?: bundledText(locale, korean, english)

    private fun bundledText(locale: String, korean: String, english: String): String = when (locale) {
        "ko-KR" -> korean
        "ja-JP" -> JapaneseTranslations.values[korean] ?: english
        "hi-IN" -> HindiTranslations.values[korean] ?: english
        "es-ES" -> SpanishTranslations.values[korean] ?: english
        else -> english
    }
}

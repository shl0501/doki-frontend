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

    fun text(korean: String, english: String): String = when (selectedLanguage.value) {
        "ko" -> korean
        "ja" -> JapaneseTranslations.values[korean] ?: english
        "hi" -> HindiTranslations.values[korean] ?: english
        "es" -> SpanishTranslations.values[korean] ?: english
        else -> english
    }

    fun text(locale: String, korean: String, english: String): String = when (locale) {
        "ko-KR" -> korean
        "ja-JP" -> JapaneseTranslations.values[korean] ?: english
        "hi-IN" -> HindiTranslations.values[korean] ?: english
        "es-ES" -> SpanishTranslations.values[korean] ?: english
        else -> english
    }
}

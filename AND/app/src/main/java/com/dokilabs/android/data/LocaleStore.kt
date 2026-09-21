package com.dokilabs.android.data

import android.content.Context
import android.content.ContextWrapper
import android.content.res.Configuration
import java.util.Locale

/** 앱 언어 선택값. 번역 리소스 전환과 다음 실행 시 복원에 사용한다. */
object LocaleStore {
    private const val PREFS = "dokilabs.preferences"
    private const val KEY = "preferred_locale"

    fun get(context: Context): String {
        val saved = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, null)
        if (saved == "ko-KR" || saved == "en-US") return saved
        return if (Locale.getDefault().language == "ko") "ko-KR" else "en-US"
    }

    fun set(context: Context, locale: String) {
        if (locale == "ko-KR" || locale == "en-US") {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY, locale).apply()
        }
    }

    fun wrap(context: Context): ContextWrapper {
        val tag = get(context)
        val locale = Locale.forLanguageTag(tag)
        Locale.setDefault(locale)
        val config = Configuration(context.resources.configuration)
        config.setLocale(locale)
        config.setLocales(android.os.LocaleList(locale))
        return ContextWrapper(context.createConfigurationContext(config))
    }

    fun text(korean: String, english: String): String =
        if (Locale.getDefault().language == "ko") korean else english
}

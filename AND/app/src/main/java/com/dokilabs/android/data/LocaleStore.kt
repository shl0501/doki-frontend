package com.dokilabs.android.data

import android.content.Context
import android.content.ContextWrapper
import android.content.res.Configuration
import java.util.Locale
import androidx.compose.runtime.mutableStateOf

/** 앱 언어 선택값. 번역 리소스 전환과 다음 실행 시 복원에 사용한다. */
object LocaleStore {
    /**
     * 서버 목록(`app.locales`)을 못 받았을 때 보여 줄 언어. 서버가 정하는 게 원칙이라 여기에는 이미
     * 콘텐츠가 다 갖춰진 언어만 둔다 — 광둥어는 서버가 켠 곳에서만 보인다.
     */
    val DEFAULT_OPTIONS: List<LocaleOption> = listOf(
        LocaleOption("ko-KR", "한국어", "ko", listOf("ko")),
        LocaleOption("en-US", "English", "en", listOf("en")),
        LocaleOption("ja-JP", "日本語", "ja", listOf("ja")),
        LocaleOption("hi-IN", "हिन्दी", "hi", listOf("hi")),
        LocaleOption("es-ES", "Español", "es", listOf("es")),
    )

    /** 지금 보여 줄 언어 선택지(이 순서). 서버 값이 바뀌면 Compose 가 다시 그린다. */
    fun options(): List<LocaleOption> = RemoteConfig.current.appLocales ?: DEFAULT_OPTIONS

    /** 언어 선택지 (태그, 이름) 목록. */
    fun optionPairs(): List<Pair<String, String>> = options().map { it.tag to it.label }

    /**
     * 앱이 고른 언어 태그. 서버 요청 언어는 이 값을 쓴다 — [Locale.getDefault] 는 안드로이드가 설정
     * 변경(다크 모드·회전·다른 화면 다녀오기) 때 폰 언어로 되돌려서, 화면은 영어인데 캐릭터는 폰 언어로
     * 받아 오는 일이 있었다. 아직 정하지 않았으면(첫 실행 전·단위 테스트) null 이고 폰 언어를 본다.
     */
    @Volatile private var selectedTag: String? = null
    /** 사용자가 이 폰에서 직접 고른 언어(저장된 값). 폰 언어로 정해진 기본값과 가른다. */
    @Volatile private var explicitTag: String? = null
    private val selectedLanguage = mutableStateOf(languageOf(tagFor(Locale.getDefault())))
    private const val PREFS = "dokilabs.preferences"
    private const val KEY = "preferred_locale"

    /**
     * 앱이 다룰 수 있는 언어인가. 콘텐츠 코드를 아는 언어면 된다 — 이미 고른 사용자는 서버 목록에서
     * 빠져도 그 언어를 그대로 쓴다.
     */
    fun isSupported(tag: String?): Boolean = tag != null && contentLocaleFor(tag) != null

    /** 서버 목록에서 이 언어의 칸. */
    fun optionFor(tag: String?): LocaleOption? = options().firstOrNull { it.tag == tag }

    /** 이 언어를 그 언어로 쓴 이름. 모르는 값은 English. */
    fun labelOf(tag: String?): String =
        optionFor(tag)?.label ?: DEFAULT_OPTIONS.firstOrNull { it.tag == tag }?.label ?: if (tag == "zh-HK") "廣東話" else "English"

    /**
     * 폰 언어 → 앱 언어. 보여 줄 언어의 폰 언어 규칙(`device`)에서 처음 맞는 것, 없으면 영어.
     * 서버는 광둥어를 홍콩·마카오 중국어와 `yue` 에만 건다 — 대만·본토 폰은 보통화라 영어로 둔다.
     */
    fun tagFor(device: Locale): String = options().firstOrNull { it.matches(device) }?.tag ?: "en-US"

    /**
     * 화면 문구·서버 문구표(`ui.copy`)가 쓰는 언어 코드. 콘텐츠 코드와 같다("ko"… 광둥어는 `yue` —
     * `zh` 로 두면 보통화 문구와 섞인다). 모르는 태그는 앞 두 글자.
     */
    fun languageOf(tag: String): String = contentLocaleFor(tag) ?: tag.substringBefore('-')

    fun get(context: Context): String {
        val saved = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, null)
        if (saved != null && isSupported(saved)) return saved
        return tagFor(Locale.getDefault())
    }

    /** 이 폰에서 사용자가 직접 고른 언어(설정·인도 질문·로그인 복원으로 저장된 값). 고른 적 없으면 null. */
    fun saved(context: Context): String? =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, null)?.takeIf { isSupported(it) }

    /** [saved] 의 메모리 사본 — context 없는 저장소 계층이 읽는다. */
    fun explicit(): String? = explicitTag

    /** 지금 앱 언어 태그("ko-KR" 등). 서버에 보내는 언어는 늘 이것이다. */
    fun current(): String = selectedTag ?: tagFor(Locale.getDefault())

    /** [selectedTag]·화면 언어·기본 로캘을 한 번에 맞춘다. */
    internal fun select(tag: String) {
        selectedTag = tag
        Locale.setDefault(Locale.forLanguageTag(tag))
        selectedLanguage.value = languageOf(tag)
    }

    /** 단위 테스트가 남긴 선택을 지운다. 다른 테스트는 폰 언어([Locale.getDefault])로 요청 언어를 정한다. */
    internal fun clearSelectionForTest() {
        selectedTag = null
        explicitTag = null
        selectedLanguage.value = languageOf(tagFor(Locale.getDefault()))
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
        if (isSupported(locale)) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY, locale).apply()
            explicitTag = locale
            select(locale)
        }
    }

    fun wrap(context: Context): ContextWrapper {
        val tag = get(context)
        explicitTag = saved(context)
        select(tag)
        val locale = Locale.forLanguageTag(tag)
        val config = Configuration(context.resources.configuration)
        config.setLocale(locale)
        config.setLocales(android.os.LocaleList(locale))
        return ContextWrapper(context.createConfigurationContext(config))
    }

    /** 지금 앱 언어 코드("ko"·"en"·"ja"·"hi"·"es"·"yue"). Compose 가 읽으면 언어가 바뀔 때 다시 그린다. */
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
        RemoteConfig.current.copy(korean, languageOf(locale)) ?: bundledText(locale, korean, english)

    private fun bundledText(locale: String, korean: String, english: String): String = when (locale) {
        "ko-KR" -> korean
        "ja-JP" -> JapaneseTranslations.values[korean] ?: english
        "hi-IN" -> HindiTranslations.values[korean] ?: english
        "es-ES" -> SpanishTranslations.values[korean] ?: english
        else -> english
    }
}

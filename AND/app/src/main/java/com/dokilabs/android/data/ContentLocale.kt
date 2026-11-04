package com.dokilabs.android.data

/**
 * UI 언어 태그를 계정 대화·스토리 언어로 변환한다. 앱이 아는 언어는 여기서, 서버 목록(app.locales)으로
 * 새로 연 언어는 그 칸의 content_locale 로 정한다. 알 수 없는 언어를 영어로 저장하지 않는다.
 */
fun contentLocaleFor(locale: String): String? = builtInContentLocale(locale)
    ?: RemoteConfig.current.appLocales?.firstOrNull { it.tag == locale }?.contentLocale

private fun builtInContentLocale(locale: String): String? = when (locale) {
    "ko-KR" -> "ko"
    "en-US" -> "en"
    "ja-JP" -> "ja"
    "hi-IN" -> "hi"
    "es-ES" -> "es"
    "zh-HK" -> "yue"
    else -> null
}

/**
 * 약관 응답 언어를 보여 줘도 되는가. 요청한 언어이거나, 한국어 밖 언어에 서버가 대신 보낸 영어
 * 약관이면 보여 준다(게시 전 언어 zh-HK). 한국어 폴백은 다른 언어 사용자에게 보여 주지 않는다.
 */
fun acceptsTermsLocale(requested: String, served: String): Boolean =
    served == requested || requested != "ko-KR" && served == "en-US"

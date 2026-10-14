package com.dokilabs.android.data

/** UI 언어 태그를 계정 대화·스토리 언어로 변환한다. 알 수 없는 언어를 영어로 저장하지 않는다. */
fun contentLocaleFor(locale: String): String? = when (locale) {
    "ko-KR" -> "ko"
    "en-US" -> "en"
    "ja-JP" -> "ja"
    "hi-IN" -> "hi"
    "es-ES" -> "es"
    else -> null
}

package com.dokilabs.android.data

import android.content.Context

/**
 * 숏츠 안내를 이미 보여 줬는가. 기기에 한 번씩만 띄운다. 해 본 사람에게는 띄우지 않는다.
 *
 * - 목록: 두 번째 영상으로 넘겼을 때 "여기서 전체 영상을 볼 수 있어요".
 * - 미리보기: 목록을 처음 열었을 때 "꾹 누르면 미리 볼 수 있어요".
 */
object ShortsHints {
    private const val PREFS = "doki.shortsHints"
    const val LIST = "list"
    const val PREVIEW = "preview"

    fun shown(context: Context, key: String): Boolean =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(key, false)

    fun markShown(context: Context, key: String) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(key, true).apply()
    }
}

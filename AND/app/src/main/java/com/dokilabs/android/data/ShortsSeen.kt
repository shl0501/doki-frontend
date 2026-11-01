package com.dokilabs.android.data

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

/**
 * 이 폰에서 재생해 본 쇼츠 id. 목록이 "안 본 N편"·"봤어요"를 그리는 데 쓴다.
 *
 * 서버에 두지 않는다 — 앱을 지우거나 폰을 바꾸면 처음부터 다시 센다. iOS·웹과도 따로 센다.
 * 너무 늘지 않게 최근 [LIMIT] 개만 남긴다.
 */
object ShortsSeen {
    private const val PREFS = "doki.shortsSeen"
    private const val KEY = "ids"
    private const val LIMIT = 2000

    /** 화면이 읽는 값. [load] 전에는 비어 있다. */
    var ids: List<Int> by mutableStateOf(emptyList())
        private set
    private var loaded = false

    fun load(context: Context) {
        if (loaded) return
        loaded = true
        val raw = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, null).orEmpty()
        ids = raw.split(',').mapNotNull { it.toIntOrNull() }
    }

    fun contains(id: Int): Boolean = id in ids

    fun mark(context: Context, id: Int) {
        load(context)
        if (id in ids) return
        ids = (ids + id).takeLast(LIMIT)
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putString(KEY, ids.joinToString(",")).apply()
    }
}

package com.dokilabs.android.data

object AffinityLabels {
    /** 이 턴부터 호감도를 숨긴다. 서버 설정(`game.affinity_hidden_after_turns`), 없으면 7. */
    fun isHidden(usedTurns: Int, assessedTurn: Int = 0): Boolean =
        maxOf(usedTurns, assessedTurn) >= RemoteConfig.current.affinityHiddenAfterTurns

    fun deltaLabel(delta: Int, category: String?, locale: String? = null): String {
        fun label(ko: String, en: String) = if (locale == null) LocaleStore.text(ko, en) else LocaleStore.text(locale, ko, en)
        if (delta == 0) return label("변화 없음", "No change")
        // 서버가 이름을 주면 그것(`game.affinity_categories`) — 새 항목도 이름이 붙는다. 없으면 앱 번역.
        val language = locale?.let(LocaleStore::languageOf) ?: LocaleStore.language()
        val categoryName = category?.let { RemoteConfig.current.affinityCategory(it, language) } ?: when (category) {
            "INTEREST" -> label("관심", "Interest")
            "CARE" -> label("배려", "Care")
            "CHARM" -> label("매력", "Charm")
            "SINCERITY" -> label("진심", "Sincerity")
            "CERTAINTY" -> label("확신", "Certainty")
            else -> null
        }
        return listOfNotNull(categoryName, if (delta > 0) "+$delta" else "$delta").joinToString(" ")
    }
}

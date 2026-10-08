package com.dokilabs.android.data

object AffinityLabels {
    fun isHidden(usedTurns: Int, assessedTurn: Int = 0): Boolean =
        maxOf(usedTurns, assessedTurn) >= 7

    fun deltaLabel(delta: Int, category: String?, locale: String? = null): String {
        fun label(ko: String, en: String) = if (locale == null) LocaleStore.text(ko, en) else LocaleStore.text(locale, ko, en)
        if (delta == 0) return label("변화 없음", "No change")
        val categoryName = when (category) {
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

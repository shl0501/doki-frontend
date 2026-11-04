package com.dokilabs.android

import com.dokilabs.android.data.AffinityLabels
import org.junit.Assert.*
import org.junit.Test

class AffinityLabelsTest {
    @Test fun scoreHidesOnSeventhReplyIncludingDelayedAndRestoredAssessments() {
        assertFalse(AffinityLabels.isHidden(6, 6))
        assertTrue(AffinityLabels.isHidden(7, 6))
        assertTrue(AffinityLabels.isHidden(7, 7))
        assertTrue(AffinityLabels.isHidden(10, 10))
        assertTrue(AffinityLabels.isHidden(0, 8))
        assertFalse(AffinityLabels.isHidden(0, 0))
    }

    @Test fun allLanguagesKeepCategoryAndSignedValue() {
        for (locale in listOf("ko-KR", "en-US", "ja-JP", "hi-IN")) {
            for (category in listOf("INTEREST", "CARE", "CHARM", "SINCERITY", "CERTAINTY")) {
                val positive = AffinityLabels.deltaLabel(3, category, locale)
                val negative = AffinityLabels.deltaLabel(-2, category, locale)
                assertTrue(positive.endsWith(" +3"))
                assertTrue(negative.endsWith(" -2"))
                assertEquals(positive.substringBeforeLast(" "), negative.substringBeforeLast(" "))
                if (locale != "ko-KR") assertFalse(Regex("[가-힣]").containsMatchIn(positive))
            }
            assertFalse(AffinityLabels.deltaLabel(0, "CARE", locale).contains("0"))
        }
    }
    @Test fun missingOrUnknownCategoryStillShowsCorrectSignedValue() {
        assertEquals("+2", AffinityLabels.deltaLabel(2, null, "en-US"))
        assertEquals("-2", AffinityLabels.deltaLabel(-2, "NEW_CATEGORY", "hi-IN"))
        assertEquals("No change", AffinityLabels.deltaLabel(0, null, "en-US"))
    }

    @Test fun serverDecidesTheHiddenTurnAndCategoryNames() {
        try {
            com.dokilabs.android.data.RemoteConfig.setForTest(com.dokilabs.android.data.RemoteConfigValues(mapOf(
                "game.affinity_hidden_after_turns" to "5",
                "game.affinity_categories" to """{"CARE":{"ko":"배려","yue":"體貼"},"NEW_CATEGORY":{"ko":"새 항목","en":"New"}}""",
            )))
            assertTrue(AffinityLabels.isHidden(5, 0))
            assertFalse(AffinityLabels.isHidden(4, 4))
            assertEquals("體貼 +3", AffinityLabels.deltaLabel(3, "CARE", "zh-HK"))
            // 서버가 새 항목을 더하면 앱을 다시 내지 않아도 이름이 붙는다.
            assertEquals("New -2", AffinityLabels.deltaLabel(-2, "NEW_CATEGORY", "en-US"))
            // 서버 표에 없는 언어는 앱 번역으로 떨어진다.
            assertEquals("Care +1", AffinityLabels.deltaLabel(1, "CARE", "en-US"))
        } finally {
            com.dokilabs.android.data.RemoteConfig.setForTest(com.dokilabs.android.data.RemoteConfigValues())
        }
    }
}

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
}

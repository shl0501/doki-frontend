package com.dokilabs.android

import com.dokilabs.android.network.DokiRepository
import org.junit.Assert.assertEquals
import org.junit.Test

class StageIntroFlowTest {
    private val choices = listOf(
        DokiRepository.StageIntroChoice("a", "first", "reply", "MONOLOGUE"),
        DokiRepository.StageIntroChoice("b", "second", "another", "MESSAGE"),
    )
    @Test fun pendingChoiceBlocksArrivalAndInvalidSelectionCannotAdvance() {
        val panels = listOf(
            DokiRepository.StageIntroPanel(3, "ARRIVAL", "here", null, actionText = "hello"),
            DokiRepository.StageIntroPanel(1, "MONOLOGUE", "legacy", null),
            DokiRepository.StageIntroPanel(2, "CHOICE", "pick", null, choices),
        )
        assertEquals(listOf(1,2), availableIntroPanels(panels, emptyMap()).map { it.no })
        assertEquals(listOf(1,2), availableIntroPanels(panels, mapOf(2 to "invalid")).map { it.no })
        assertEquals(listOf(1,2,3), availableIntroPanels(panels, mapOf(2 to "b")).map { it.no })
    }
    @Test fun unknownAndMalformedChoiceDoNotBlockLegacyContent() {
        val panels = listOf(
            DokiRepository.StageIntroPanel(1, "MONOLOGUE", "old", null),
            DokiRepository.StageIntroPanel(2, "CHOICE", "broken", null),
            DokiRepository.StageIntroPanel(3, "TRANSITION", "go", null),
            DokiRepository.StageIntroPanel(4, "FUTURE", "unknown", null),
        )
        assertEquals(listOf(1,3), availableIntroPanels(panels, emptyMap()).map { it.no })
    }
    @Test fun openingCardsAreSeparateFromTheMessageFeed() {
        val presentation = DokiRepository.StageIntroPresentation("Cover", "Setup", "strangers", "hospital", "night", listOf(1,2))
        val panels = listOf(
            DokiRepository.StageIntroPanel(1, "MONOLOGUE", "intro one", null, presentation = presentation),
            DokiRepository.StageIntroPanel(2, "MONOLOGUE", "intro two", null),
            DokiRepository.StageIntroPanel(3, "MESSAGE", "hello", null),
        )
        assertEquals(listOf(1,2), storyProloguePanels(panels).map { it.no })
        assertEquals(listOf(3), storyFeedPanels(panels).map { it.no })
        assertEquals(listOf(1,2,3), storyFeedPanels(panels.map { it.copy(presentation = null) }).map { it.no })
    }
}

package com.dokilabs.android.network

import org.junit.Assert.*
import org.junit.Test

class ConversationStreamProgressTest {
    @Test fun committedResultCarriesTheTurnNumberOfOutputReady() {
        val progress = ConversationStreamProgress()
        progress.accept("output_ready", "{\"turnNo\":4,\"segments\":[{\"text\":\"hi\"}]}")
        assertEquals(4, progress.result(true, "turn").turnNo)
    }
    @Test fun uncommittedResultHasNoTurnNumber() {
        val progress = ConversationStreamProgress()
        progress.accept("accepted", "{\"turnNo\":4}")
        assertNull(progress.result(true, "turn").turnNo)
    }
    @Test fun acceptedOrEofWithoutOutputIsNotSuccess() {
        val progress = ConversationStreamProgress()
        progress.accept("accepted", "{}")
        val result = progress.result(true, "existing-turn")
        assertTrue(result.opened)
        assertFalse(result.committed)
        assertEquals("existing-turn", result.turnId)
        assertEquals("INCOMPLETE_RESPONSE", result.failureCode)
    }
    @Test fun permanentFailureIsVisibleAndDoesNotCommitPartialAnswer() {
        val progress = ConversationStreamProgress()
        assertEquals(listOf("partial"), progress.accept("sentence", "{\"text\":\"partial\"}"))
        progress.accept("failed", "{\"errorCode\":\"BUDGET_EXHAUSTED\",\"retryable\":false}")
        assertFalse(progress.result(true, "turn").committed)
        assertTrue(progress.result(true, "turn").terminalFailure)
        assertEquals("BUDGET_EXHAUSTED", progress.result(true, "turn").failureCode)
        assertTrue(progress.accept("output_ready", "{\"segments\":[]}").isEmpty())
        assertFalse(progress.committed)
    }
    @Test fun resumedSegmentsAreNotDisplayedTwiceAndCommitNeedsOutputReady() {
        val progress = ConversationStreamProgress()
        val segment = "{\"segmentId\":\"s1\",\"text\":\"hello\"}"
        assertEquals(listOf("hello"), progress.accept("sentence", segment))
        assertTrue(progress.accept("sentence", segment).isEmpty())
        assertFalse(progress.committed)
        assertTrue(progress.accept("output_ready", "{\"segments\":[{\"text\":\"hello\"}]}").isEmpty())
        assertTrue(progress.result(true, "same-turn").committed)
        assertEquals("hello", progress.reply)
        assertNull(progress.result(true, "same-turn").failureCode)
    }
    @Test fun outputReadyWithoutSentencesDisplaysTheCompleteAnswerOnce() {
        val progress = ConversationStreamProgress()
        val output = "{\"segments\":[{\"text\":\"one\"},{\"text\":\"two\"}]}"
        assertEquals(listOf("one two"), progress.accept("output_ready", output))
        assertTrue(progress.accept("output_ready", output).isEmpty())
    }
    @Test fun delayedAssessmentFailureDoesNotUndoAnAlreadyCommittedAnswer() {
        val progress = ConversationStreamProgress()
        progress.accept("output_ready", "{\"segments\":[{\"text\":\"answer\"}]}")
        progress.accept("failed", "{\"errorCode\":\"ASSESSMENT_DELAYED\",\"retryable\":false}")
        assertTrue(progress.committed)
        assertNull(progress.result(true, "turn").failureCode)
        assertFalse(progress.result(true, "turn").terminalFailure)
    }
    @Test fun retryableServerFailureStillEndsTheCurrentAttempt() {
        val progress = ConversationStreamProgress()
        progress.accept("failed", "{\"errorCode\":\"TEMPORARY\",\"retryable\":true}")
        assertFalse(progress.committed)
        assertTrue(progress.result(true, "turn").terminalFailure)
        assertEquals("TEMPORARY", progress.result(true, "turn").failureCode)
    }

    private fun draft(seq: Int, text: String, id: String = "d1") =
        "{\"generationJobId\":\"j\",\"attempt\":1,\"draftId\":\"$id\",\"seq\":$seq,\"text\":\"$text\"}"

    @Test fun draftsAreIgnoredWhenTheCallerDoesNotDrawThem() {
        val progress = ConversationStreamProgress()
        assertTrue(progress.acceptUpdates("draft_delta", draft(0, "안녕")).isEmpty())
        assertEquals(listOf("안녕."), progress.accept("sentence", "{\"text\":\"안녕.\"}"))
    }

    @Test fun sentencesAreDroppedOnceDraftsWereShown() {
        val progress = ConversationStreamProgress(useDrafts = true)
        assertEquals(listOf(ConversationStreamUpdate.DraftDelta("안녕")), progress.acceptUpdates("draft_delta", draft(0, "안녕")))
        assertTrue(progress.acceptUpdates("sentence", "{\"text\":\"안녕.\"}").isEmpty())
        assertTrue(progress.acceptUpdates("output_ready", "{\"segments\":[{\"text\":\"안녕.\"}]}").isEmpty())
        assertEquals("안녕.", progress.reply)
    }

    @Test fun sentencesStillFlowWhenNoDraftArrives() {
        val progress = ConversationStreamProgress(useDrafts = true)
        assertEquals(listOf(ConversationStreamUpdate.Sentence("하나.")), progress.acceptUpdates("sentence", "{\"text\":\"하나.\"}"))
    }

    @Test fun replayedDraftSeqIsIgnoredAndGapClearsTheDraft() {
        val progress = ConversationStreamProgress(useDrafts = true)
        progress.acceptUpdates("draft_delta", draft(0, "가"))
        progress.acceptUpdates("draft_delta", draft(1, "나"))
        assertTrue("이어받기 GET 이 앞 조각을 또 준다", progress.acceptUpdates("draft_delta", draft(1, "나")).isEmpty())
        assertEquals(listOf(ConversationStreamUpdate.DraftReset), progress.acceptUpdates("draft_delta", draft(5, "라")))
        assertTrue("못 믿게 된 초안은 더 잇지 않는다", progress.acceptUpdates("draft_delta", draft(6, "마")).isEmpty())
    }

    @Test fun draftResetAndFailureClearTheDraft() {
        val progress = ConversationStreamProgress(useDrafts = true)
        progress.acceptUpdates("draft_delta", draft(0, "가"))
        assertEquals(listOf(ConversationStreamUpdate.DraftReset), progress.acceptUpdates("draft_reset", "{\"attempt\":1,\"discardedDraftId\":\"d1\"}"))
        assertEquals(listOf(ConversationStreamUpdate.DraftDelta("새")), progress.acceptUpdates("draft_delta", draft(0, "새", id = "d2")))
        assertEquals(listOf(ConversationStreamUpdate.DraftReset), progress.acceptUpdates("failed", "{\"errorCode\":\"X\"}"))
    }
}

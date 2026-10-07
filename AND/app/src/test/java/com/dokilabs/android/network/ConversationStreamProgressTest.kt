package com.dokilabs.android.network

import org.junit.Assert.*
import org.junit.Test

class ConversationStreamProgressTest {
    @Test fun acceptedOrEofWithoutOutputIsNotSuccess() {
        val progress = ConversationStreamProgress()
        progress.accept("accepted", "{}")
        val result = progress.result(true, "existing-turn")
        assertTrue(result.opened)
        assertFalse(result.committed)
        assertEquals("existing-turn", result.turnId)
        assertFalse(result.fallbackAllowed)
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
}

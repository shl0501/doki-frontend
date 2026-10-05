package com.dokilabs.android

import com.dokilabs.android.data.CallOutcome
import com.dokilabs.android.data.DokiPost
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

class ScreenRulesTest {
    private fun post(id: Int, createdAt: String?, girlfriendOnly: Boolean = false) =
        DokiPost(id, "c1", "name", "", null, 0, isGirlfriendOnly = girlfriendOnly, createdAt = createdAt)

    @Test fun profileGridIsNewestFirstWithUndatedPostsLast() {
        val posts = listOf(
            post(1, "2026-01-01T00:00:00Z"),
            post(2, null),
            post(3, "2026-03-01T00:00:00Z"),
            post(4, ""),
            post(5, "2026-02-01T09:00:00+09:00"),
        )
        assertEquals(listOf(3, 5, 1, 4, 2), profileGridPosts(posts, girlfriendOnly = false).map { it.id })
    }

    @Test fun profileGridComparesInstantsNotStrings() {
        // 문자열로 비교하면 "+09:00" 쪽이 늦어 보이지만 실제로는 UTC 01:00 이라 더 이르다.
        val posts = listOf(
            post(1, "2026-05-01T10:00:00+09:00"),
            post(2, "2026-05-01T02:00:00Z"),
        )
        assertEquals(listOf(2, 1), profileGridPosts(posts, girlfriendOnly = false).map { it.id })
    }

    @Test fun profileGridTieBreaksByIdAndSplitsGirlfriendOnly() {
        val posts = listOf(
            post(10, "2026-01-01T00:00:00Z"),
            post(11, "2026-01-01T00:00:00Z"),
            post(12, "2026-01-02T00:00:00Z", girlfriendOnly = true),
            post(13, "2026-01-03T00:00:00Z", girlfriendOnly = true),
        )
        assertEquals(listOf(11, 10), profileGridPosts(posts, girlfriendOnly = false).map { it.id })
        assertEquals(listOf(13, 12), profileGridPosts(posts, girlfriendOnly = true).map { it.id })
    }

    @Test fun shortsPlayerStartsAtTappedIndexInGridOrder() {
        val ids = listOf(7, 3, 9, 1)
        assertEquals(2, shortsStartIndex(ids, 9))
        assertEquals(0, shortsStartIndex(ids, null))
        assertEquals(0, shortsStartIndex(ids, 42))
    }

    @Test fun callTurnNeedsAStartedCall() {
        assertFalse(canSendCallTurn("안녕", callId = null, turnsExhausted = false, didConfess = false))
        assertTrue(canSendCallTurn("안녕", callId = 5, turnsExhausted = false, didConfess = false))
        assertFalse(canSendCallTurn("  ", callId = 5, turnsExhausted = false, didConfess = false))
        assertFalse(canSendCallTurn("안녕", callId = 5, turnsExhausted = true, didConfess = false))
        assertFalse(canSendCallTurn("안녕", callId = 5, turnsExhausted = false, didConfess = true))
    }

    @Test fun missingSettlementIsNeverASuccess() {
        val outcome = confessionOutcome(ended = null, stage = 2)
        assertFalse(outcome.missionCleared)
        assertFalse(outcome.settled)
        assertEquals(2, outcome.stage)

        val server = CallOutcome(missionCleared = true, stage = 3, resultVideoUrl = null, finalDialogue = null)
        assertSame(server, confessionOutcome(server, stage = 2))
    }
}

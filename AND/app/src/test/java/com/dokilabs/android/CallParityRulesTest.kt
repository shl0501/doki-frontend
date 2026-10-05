package com.dokilabs.android

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class CallParityRulesTest {
    // ---- 여자친구 판정 ----

    @Test fun girlfriendIsStageThreeOrAbove() {
        assertFalse(isGirlfriendStage(null))
        assertFalse(isGirlfriendStage(0))
        assertFalse(isGirlfriendStage(2))
        assertTrue(isGirlfriendStage(3))
    }

    // ---- 여자친구 통화 단계 뽑기 (iOS LastCallStage.pick) ----

    @Test fun pickReturnsNullWhenNothingUnlocked() {
        assertNull(pickCallStage(emptyList(), last = 2))
    }

    @Test fun pickUsesTheOnlyStageEvenIfItWasLast() {
        assertEquals(1, pickCallStage(listOf(1), last = 1) { 0 })
    }

    @Test fun pickNeverRepeatsTheLastStageWhenThereIsAChoice() {
        // 난수가 어느 자리를 고르든 직전 단계(2)는 나오지 않는다.
        for (slot in 0..1) {
            val picked = pickCallStage(listOf(1, 2, 3), last = 2) { slot }
            assertTrue(picked == 1 || picked == 3)
        }
    }

    @Test fun pickFallsBackToAllWhenLastIsUnknown() {
        assertEquals(3, pickCallStage(listOf(1, 2, 3), last = null) { 2 })
        // 직전 값이 목록에 없으면(잠겼다 등) 전부가 후보다.
        assertEquals(3, pickCallStage(listOf(1, 3), last = 2) { 1 })
    }

    // ---- 통화 탭 거르기·나누기 (iOS ChatListView) ----

    private data class Row(val name: String, val handle: String, val stage: Int?)

    private val rows = listOf(
        Row("이서연", "seoyeon", 3),
        Row("Hana", "hana_k", 1),
        Row("민지", "minji", null),
        Row("하나린", "rin", 3),
    )

    private fun sections(query: String, filter: CallsFilter) =
        callsTabSections(rows, query, filter, { it.name }, { it.handle }, { isGirlfriendStage(it.stage) })

    @Test fun allSplitsIntoGirlfriendAndChallengingSections() {
        val s = sections("", CallsFilter.All)
        assertEquals(listOf("이서연", "하나린"), s.girlfriends.map { it.name })
        assertEquals(listOf("Hana", "민지"), s.challenges.map { it.name })
    }

    @Test fun filterKeepsOnlyOneSection() {
        assertTrue(sections("", CallsFilter.Girlfriend).challenges.isEmpty())
        assertTrue(sections("", CallsFilter.Challenging).girlfriends.isEmpty())
        assertEquals(2, sections("", CallsFilter.Challenging).challenges.size)
    }

    @Test fun searchMatchesNameOrHandleIgnoringCaseAndSpaces() {
        assertEquals(listOf("Hana"), sections("  HANA ", CallsFilter.All).challenges.map { it.name })
        assertEquals(listOf("하나린"), sections("rin", CallsFilter.All).girlfriends.map { it.name })
        assertTrue(sections("없는이름", CallsFilter.All).isEmpty)
    }

    @Test fun searchAndFilterCombine() {
        // "하나" 는 여자친구(하나린)에만 걸린다 — 도전 중 거르개를 고르면 비어야 한다.
        assertTrue(sections("하나", CallsFilter.Challenging).isEmpty)
        assertEquals(1, sections("하나", CallsFilter.Girlfriend).girlfriends.size)
    }

    @Test fun filterCountsIgnoreSearch() {
        val gf: (Row) -> Boolean = { isGirlfriendStage(it.stage) }
        assertEquals(4, callsFilterCount(rows, CallsFilter.All, gf))
        assertEquals(2, callsFilterCount(rows, CallsFilter.Girlfriend, gf))
        assertEquals(2, callsFilterCount(rows, CallsFilter.Challenging, gf))
    }

    @Test fun shortLabelMatchesIos() {
        assertEquals("첫 대화 전", relationshipShortLabel(null))
        assertEquals("첫 대화 전", relationshipShortLabel(0))
        assertEquals("알아가는 중", relationshipShortLabel(1))
        assertEquals("썸타는 중", relationshipShortLabel(2))
        assertEquals("여자친구", relationshipShortLabel(3))
        assertEquals("여자친구", relationshipShortLabel(9))
    }
}

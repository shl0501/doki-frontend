package com.dokilabs.android.call

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.yield
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class StreamTextPacerTest {

    /** 가짜 시계. sleep 은 시계만 넘기고 차례를 넘긴다 — 실제로 기다리지 않는다. */
    private class Clock {
        var now = 0L
        val sleep: suspend (Long) -> Unit = { now += it; yield() }
    }

    private fun CoroutineScope.pacer(clock: Clock, onReveal: (String) -> Unit) =
        StreamTextPacer(this, now = { clock.now }, sleep = clock.sleep, onReveal = onReveal)

    /** drain 은 자기도 시계를 넘겨 시각이 흐려진다. 시각을 재는 테스트는 차례만 넘기며 기다린다. */
    private suspend fun settle() = repeat(5_000) { yield() }

    @Test fun revealsLettersInOrderAtBaseRate() = runBlocking {
        val clock = Clock()
        val shown = StringBuilder()
        val times = mutableListOf<Long>()
        val pacer = pacer(clock) { shown.append(it); times += clock.now }
        pacer.append("안녕하세요")
        pacer.finishInput()
        settle()
        assertEquals("안녕하세요", shown.toString())
        // 첫 글자는 즉시, 이후 20자/초 → 글자당 50ms.
        assertEquals(listOf(0L, 50L, 100L, 150L, 200L), times)
    }

    @Test fun pausesOnlyAtConfirmedSentenceBoundary() = runBlocking {
        val clock = Clock()
        val times = mutableListOf<Long>()
        val pacer = pacer(clock) { times += clock.now }
        pacer.append("가. 나")
        pacer.finishInput()
        settle()
        // '.' 뒤 공백이 확정돼 한 박자(0.35초) 더 쉰다.
        assertEquals(listOf(0L, 50L, 450L, 500L), times)

        val decimal = Clock()
        val decimalTimes = mutableListOf<Long>()
        val other = pacer(decimal) { decimalTimes += decimal.now }
        other.append("3.14")
        other.finishInput()
        settle()
        assertEquals(listOf(0L, 50L, 100L, 150L), decimalTimes)
    }

    @Test fun catchesUpUpToTwiceWhenBacklogIsLarge() = runBlocking {
        val clock = Clock()
        var last = 0L
        var count = 0
        val pacer = pacer(clock) { count += 1; last = clock.now }
        pacer.append("가".repeat(440))
        pacer.finishInput()
        settle()
        repeat(5_000) { yield() }
        assertEquals(440, count)
        // 440 > 220 → 2배(40자/초)로 잠근다 = 글자당 25ms. 기본 속도였다면 22초다.
        assertEquals(439L * 25, last)
    }

    @Test fun resetDiscardsBufferedLetters() = runBlocking {
        val clock = Clock()
        val shown = StringBuilder()
        val pacer = pacer(clock) { shown.append(it) }
        pacer.append("가나다라마바사")
        yield(); yield()
        pacer.reset()
        pacer.drain()
        assertTrue(shown.length < 7)
        assertEquals(0, pacer.backlog)
    }

    /** 화면 대신 줄 목록과 임시 자막을 들고 있는 하네스. */
    private class Screen {
        var nextId = 0L
        val lines = linkedMapOf<Long, String>()
        var provisional: String? = null
        val removed = mutableListOf<Long>()
        fun texts() = lines.values.toList()
    }

    private fun CoroutineScope.presenter(clock: Clock, screen: Screen) = CallSubtitlePresenter(
        newPacer = { reveal -> StreamTextPacer(this, now = { clock.now }, sleep = clock.sleep, onReveal = reveal) },
        appendLine = { text -> val id = screen.nextId++; screen.lines[id] = text; id },
        removeLines = { ids -> ids.forEach { screen.lines.remove(it); screen.removed += it } },
        setProvisional = { screen.provisional = it },
    )

    @Test fun draftsThatMatchTheReplyAreNotRetyped() = runBlocking {
        val clock = Clock()
        val screen = Screen()
        val presenter = presenter(clock, screen)
        presenter.beginTurn()
        presenter.appendDraft("안녕. 오늘")
        presenter.appendDraft(" 어땠어?")
        assertTrue(presenter.commit("안녕. 오늘 어땠어?"))
        assertEquals(listOf("안녕.", "오늘 어땠어?"), screen.texts())
        assertTrue("정본과 같으면 지우지 않는다", screen.removed.isEmpty())
        assertNull(screen.provisional)
        assertFalse(presenter.presenting)
    }

    @Test fun draftsThatDifferAreReplacedByTheCommittedReply() = runBlocking {
        val clock = Clock()
        val screen = Screen()
        val presenter = presenter(clock, screen)
        presenter.beginTurn()
        presenter.appendDraft("초안 문장.")
        assertTrue(presenter.commit("고친 문장."))
        assertEquals(listOf("고친 문장."), screen.texts())
    }

    @Test fun provisionalSubtitleGrowsWhileTyping() = runBlocking {
        val clock = Clock()
        val seen = mutableListOf<String?>()
        val tracking = CallSubtitlePresenter(
            newPacer = { reveal -> StreamTextPacer(this, now = { clock.now }, sleep = clock.sleep, onReveal = reveal) },
            appendLine = { 0L },
            removeLines = {},
            setProvisional = { seen += it },
        )
        tracking.beginTurn()
        tracking.appendDraft("가나다")
        tracking.commit("가나다")
        assertEquals(listOf(null, "가", "가나", "가나다", null), seen)
    }

    @Test fun clearDraftRemovesThisTurnsLinesOnly() = runBlocking {
        val clock = Clock()
        val screen = Screen()
        screen.lines[-1] = "나: 안녕"
        val presenter = presenter(clock, screen)
        presenter.beginTurn()
        presenter.appendDraft("하나. 둘. ")
        // 다 흘릴 때까지 돌린다.
        repeat(200) { yield() }
        presenter.clearDraft()
        assertEquals(listOf("나: 안녕"), screen.texts())
        assertNull(screen.provisional)
    }

    @Test fun sentencesWithoutDraftsAreJoinedAndPaced() = runBlocking {
        val clock = Clock()
        val screen = Screen()
        val presenter = presenter(clock, screen)
        presenter.beginTurn()
        presenter.appendSentence("하나.")
        presenter.appendSentence("둘.")
        assertTrue(presenter.commit("하나. 둘."))
        assertEquals(listOf("하나.", "둘."), screen.texts())
        assertTrue(screen.removed.isEmpty())
    }

    @Test fun replyWithoutDraftsIsPacedFromTheStart() = runBlocking {
        val clock = Clock()
        val screen = Screen()
        val presenter = presenter(clock, screen)
        presenter.beginTurn()
        assertTrue(presenter.commit("첫 마디야. 반가워!"))
        assertEquals(listOf("첫 마디야.", "반가워!"), screen.texts())
        assertTrue("흘렸으면 시간이 걸린다", clock.now > 500)
    }

    @Test fun newTurnSettlesACommittedReplyInsteadOfDeletingIt() = runBlocking {
        val clock = Clock()
        val screen = Screen()
        val presenter = presenter(clock, screen)
        presenter.beginTurn()
        presenter.appendDraft("첫 마디가 아주 길게 이어지는 중이야. 끝까지")
        val committing = launch { presenter.commit("첫 마디가 아주 길게 이어지는 중이야. 끝까지 들어 줘.") }
        repeat(5) { yield() }
        // 첫 마디가 흐르는 도중 사용자가 말을 걸었다.
        presenter.beginTurn()
        committing.join()
        assertEquals(listOf("첫 마디가 아주 길게 이어지는 중이야.", "끝까지 들어 줘."), screen.texts())
        assertNull(screen.provisional)
    }

    @Test fun newTurnDropsAnUncommittedDraft() = runBlocking {
        val clock = Clock()
        val screen = Screen()
        val presenter = presenter(clock, screen)
        presenter.beginTurn()
        presenter.appendDraft("하나. 둘")
        repeat(200) { yield() }
        presenter.beginTurn()
        assertTrue(screen.texts().isEmpty())
    }

    @Test fun sentenceBufferKeepsDecimalsAndSplitsOnWhitespace() {
        assertEquals(listOf("3.14는 원주율이야.", "알지?!", "응"), sentencesIn("3.14는 원주율이야.  알지?! 응"))
    }
}

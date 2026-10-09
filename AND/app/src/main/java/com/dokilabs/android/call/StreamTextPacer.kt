package com.dokilabs.android.call

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlin.math.roundToLong

/**
 * 서버가 덩어리로 주는 대사를 화면에서 **한 글자씩** 풀어 준다 — iOS `StreamTextPacer.swift`,
 * 웹 `streamTextPacer.ts` 포팅.
 *
 * chat-svc 는 Gemini 청크(대개 39~56자)를 그대로 흘린다. 받는 즉시 그리면 45자가 한 번에
 * 튀어나온다. 글자 단위로 내면 첫 글자가 도착 즉시 나가고 간격이 늘 일정하다. 대신 **문장
 * 끝에서만** 한 박자(0.35초) 쉬어 숨 고르는 자리를 만든다.
 *
 * 속도는 서버 전송이 끝난 뒤 한 번 정하고 그 턴이 끝날 때까지 안 바꾼다(`lockedRate`) —
 * 매 글자마다 남은 버퍼를 보고 다시 계산하면 한 문장 안에서도 빨라졌다 느려진다.
 *
 * 한 스레드(메인)에서만 부른다. [now]·[sleep] 은 테스트가 시계를 갈아 끼우는 자리다.
 */
internal class StreamTextPacer(
    private val scope: CoroutineScope,
    private val baseRate: Double = BASE_RATE_CPS,
    private val catchUpThreshold: Int = CATCH_UP_BACKLOG,
    private val now: () -> Long = { System.nanoTime() / 1_000_000 },
    private val sleep: suspend (Long) -> Unit = { delay(it) },
    private val onReveal: (String) -> Unit,
) {
    companion object {
        /** 기본 속도(초당 글자). 웹 `PACER_BASE_RATE_CPS`·iOS 와 같다. */
        const val BASE_RATE_CPS = 20.0
        /** 이만큼 밀리면 최대 2배까지 빨라진다. 낮으면 거의 모든 턴이 가속 상태가 된다. */
        const val CATCH_UP_BACKLOG = 220
        /** drain 이 버퍼를 다시 보는 간격. */
        const val DRAIN_POLL_MS = 50L
        /** 이보다 많이 밀렸으면(앱이 잠깐 바빴다) 기준 시각을 지금으로 당긴다. */
        private const val MAX_LAG_MS = 500L
    }

    private val buffer = ArrayDeque<String>()
    private var lockedRate: Double? = null
    /** 청크가 문장부호에서 끝났을 때 다음 글자를 보고 경계를 확정하려고 기다린다. */
    private var pendingSentenceBoundary = false
    /** 서버가 더 보낼 게 없다. 남은 글자만 흘려보내면 이 턴이 끝난다. */
    private var inputFinished = false
    private var job: Job? = null
    /** reset 마다 오른다. 돌던 루프는 자기 epoch 이 아니면 스스로 접는다. */
    private var epoch = 0

    /** 버퍼에 남은 글자 수. 테스트·진단용. */
    val backlog: Int get() = buffer.size

    /** 서버에서 받은 조각을 넣는다. 표시는 이 호출과 무관하게 제 속도로 진행된다. */
    fun append(text: String) {
        if (text.isEmpty()) return
        buffer.addAll(lettersOf(text))
        inputFinished = false
        start()
    }

    /** 서버 전송이 끝났다. **남은 걸 쏟아내지 않는다** — 서버는 2.8초에 끝나도 화면은 15초짜리다. */
    fun finishInput() {
        inputFinished = true
    }

    /** 버퍼가 다 흘러나갈 때까지 기다린다. 부르는 쪽은 이걸 기다린 뒤 정본으로 맞춘다. */
    suspend fun drain() {
        val mine = epoch
        while (epoch == mine && (buffer.isNotEmpty() || job != null)) sleep(DRAIN_POLL_MS)
    }

    /** 버린다. 초안이 무효가 됐거나(`draft_reset`) 턴이 폐기될 때. reset 뒤에도 다시 append 할 수 있다. */
    fun reset() {
        epoch += 1
        job?.cancel()
        job = null
        buffer.clear()
        inputFinished = false
        lockedRate = null
        pendingSentenceBoundary = false
    }

    private fun start() {
        if (job != null) return
        val mine = epoch
        job = scope.launch {
            try {
                loop(mine)
            } finally {
                if (epoch == mine) job = null
            }
            // reset 직후 append 가 옛 루프가 잠든 사이 들어왔으면 새로 돈다.
            if (epoch == mine && buffer.isNotEmpty()) start()
        }
    }

    private suspend fun CoroutineScope.loop(mine: Int) {
        // **첫 글자는 즉시 낸다.** 다음 글자를 낼 **시각**을 기준으로 돈다 — sleep(간격) 을 반복하면
        // 늦은 만큼이 쌓여 뒤로 갈수록 느려진다. 목표 시각에서 지금을 빼면 오차가 상쇄된다.
        var due = now()
        while (isActive && epoch == mine) {
            if (pendingSentenceBoundary && buffer.isNotEmpty()) {
                pendingSentenceBoundary = false
                val pause = DialoguePacing.confirmedPause(buffer.first())
                if (pause > 0) {
                    sleep((pause * 1000).roundToLong())
                    if (epoch != mine) return
                    due = now()
                }
            }
            val letter = buffer.removeFirstOrNull() ?: return
            onReveal(letter)
            val next = buffer.firstOrNull()
            val seconds = DialoguePacing.revealInterval(letter, next, inputFinished, currentRate())
            pendingSentenceBoundary = DialoguePacing.awaitsBoundaryConfirmation(letter, next, inputFinished)
            due += (seconds * 1000).roundToLong()
            val wait = due - now()
            if (wait > 0) sleep(wait)
            else if (wait < -MAX_LAG_MS) due = now()
        }
    }

    /** 이번 턴의 속도. **전송이 끝난 뒤에만 잠근다** — 첫 델타는 2자라 그때 재면 늘 기본 속도다. */
    private fun currentRate(): Double {
        lockedRate?.let { return it }
        val backlog = buffer.size
        val rate = if (backlog > catchUpThreshold) baseRate * minOf(2.0, backlog.toDouble() / catchUpThreshold) else baseRate
        if (inputFinished) lockedRate = rate
        return rate
    }
}

/**
 * 통화 자막 한 턴을 흘리고 정본과 맞춘다 — iOS `VideoCallView`·웹 `useCallTurn` 의
 * appendDraft / clearDraft / commit 자리를 한데 모았다.
 *
 * - 초안(또는 초안을 안 주는 서버의 sentence)은 페이서로 한 글자씩 흘린다. 흐르는 문장은
 *   [setProvisional] 로 임시 말풍선에, 끝난 문장은 [appendLine] 으로 기록에 붙는다.
 * - 정본이 오면 **흐르던 자막을 끊지 않는다.** 남은 글자를 다 흘린 뒤, 화면에 붙인 문장과
 *   정본이 다를 때만 이번 턴 줄을 정본으로 갈아 끼운다(처음부터 다시 타이핑하지 않는다).
 * - 초안 없이 정본만 온 턴(구버전·재접속·첫 마디)도 같은 속도로 흘린다.
 *
 * 메인 스레드에서만 부른다.
 */
internal class CallSubtitlePresenter(
    private val newPacer: (onReveal: (String) -> Unit) -> StreamTextPacer,
    private val appendLine: (String) -> Long,
    private val removeLines: (List<Long>) -> Unit,
    private val setProvisional: (String?) -> Unit,
) {
    private val turn = DialogueSubtitleTurn()
    private var pacer: StreamTextPacer? = null
    private var seq = 0
    /** 이번 턴에 sentence 를 하나라도 흘렸다. 다음 문장 앞에 띄어쓰기를 넣어 경계를 확정한다. */
    private var sentenceStreamed = false
    /** 정본을 받았는데 아직 흘리는 중이다. 다음 턴이 끼어들면 이걸로 바로 마무리한다. */
    private var pendingCanonical: String? = null

    /** 지금 흘리는 중인가. */
    val presenting: Boolean get() = pacer != null

    /**
     * 새 턴을 연다. 앞 턴이 정본까지 받고 흘리는 중이면 **지우지 않고** 정본으로 즉시 마무리한다 —
     * 웹은 여기서 지우는데, 첫 마디가 흐르는 도중 말을 걸면 첫 마디가 통째로 사라졌다.
     * 정본을 못 받은 초안은 버린다.
     */
    fun beginTurn() {
        val canonical = pendingCanonical
        seq += 1
        pacer?.reset()
        pacer = null
        if (canonical != null) settle(canonical) else removeLines(turn.cancel())
        setProvisional(null)
        sentenceStreamed = false
        pendingCanonical = null
    }

    /** 초안 조각. */
    fun appendDraft(delta: String) = feed(delta)

    /** 초안을 안 주는 서버의 문장. 문장 사이 공백을 넣어야 버퍼가 경계를 확정한다. */
    fun appendSentence(sentence: String) {
        feed(if (sentenceStreamed) " $sentence" else sentence)
        sentenceStreamed = true
    }

    /** 초안 무효(`draft_reset`·실패). 흐르던 것과 이번 턴에 붙인 줄을 지운다. */
    fun clearDraft() {
        pacer?.reset()
        pacer = null
        removeLines(turn.cancel())
        setProvisional(null)
        sentenceStreamed = false
    }

    /**
     * 정본. 흐르던 게 있으면 다 흘린 뒤 맞추고, 없으면 정본을 같은 속도로 흘린다.
     * @return 이 턴이 끝까지 그려졌으면 true. 그 사이 다음 턴이 시작됐으면 false.
     */
    suspend fun commit(whole: String): Boolean {
        val text = whole.trim()
        val running = pacer
        if (running == null) return presentCanonical(text)
        val mine = seq
        pendingCanonical = text
        running.finishInput()
        running.drain()
        if (mine != seq || running !== pacer) return false
        pacer = null
        pendingCanonical = null
        settle(text)
        return true
    }

    /**
     * 정본 없이 스트림이 끝났다(첫 마디가 끊겼다 등). 흐르던 건 끝까지 흘리고 화면에 보인
     * 그대로 둔다 — 반쯤 흐르다 멈춘 임시 말풍선이 남지 않게.
     */
    suspend fun finishAsShown() {
        val running = pacer ?: return
        val mine = seq
        running.finishInput()
        running.drain()
        if (mine != seq || running !== pacer) return
        pacer = null
        for (sentence in turn.finish()) turn.recordDisplayed(appendLine(sentence), sentence)
        setProvisional(null)
        turn.complete()
    }

    /** 초안 없이 정본만 왔다. 같은 페이서로 처음부터 흘린다. */
    suspend fun presentCanonical(whole: String): Boolean {
        val text = whole.trim()
        pacer?.reset()
        pacer = null
        removeLines(turn.cancel())
        setProvisional(null)
        if (text.isEmpty()) return false
        val mine = seq
        val running = newPacer { letter -> if (mine == seq) reveal(letter) }
        pacer = running
        pendingCanonical = text
        running.append(text)
        running.finishInput()
        running.drain()
        if (mine != seq || running !== pacer) return false
        pacer = null
        pendingCanonical = null
        settle(text)
        return true
    }

    private fun feed(text: String) {
        if (text.isEmpty()) return
        val running = pacer ?: run {
            val mine = seq
            newPacer { letter -> if (mine == seq) reveal(letter) }.also { pacer = it }
        }
        running.append(text)
    }

    private fun reveal(letter: String) {
        for (sentence in turn.append(letter)) turn.recordDisplayed(appendLine(sentence), sentence)
        setProvisional(turn.current.takeIf { it.isNotEmpty() })
    }

    /** 남은 꼬리를 붙이고, 정본과 다를 때만 이번 턴 줄을 갈아 끼운다. */
    private fun settle(canonical: String) {
        for (sentence in turn.finish()) turn.recordDisplayed(appendLine(sentence), sentence)
        setProvisional(null)
        // 안전 가드나 재시도가 초안을 고쳤다면 서버 정본으로 이번 문장들만 맞춘다.
        val fix = turn.reconciliation(sentencesIn(canonical))
        removeLines(fix.removeIds)
        fix.appendTexts.forEach { appendLine(it) }
        turn.complete()
    }
}

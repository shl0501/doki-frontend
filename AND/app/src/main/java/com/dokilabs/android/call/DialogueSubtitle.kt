package com.dokilabs.android.call

/*
 * 통화 자막을 문장 말풍선으로 나누고, 한 턴에 화면에 붙인 문장을 추적한다.
 * iOS `DialogueSentenceBuffer`·`DialogueSubtitleTurn`, 웹 `dialogueSentenceBuffer.ts`·
 * `dialogueSubtitleTurn.ts` 의 포팅이다. 안드로이드 의존이 없어 JVM 테스트로 검증한다.
 */

/** 문장 종결 부호. 웹 `SENTENCE_ENDERS`·iOS 와 같다. */
internal val SENTENCE_ENDERS: Set<String> = setOf(".", "!", "?", "…", "~")

internal fun isWhitespaceLetter(letter: String): Boolean =
    letter.isNotEmpty() && letter.codePoints().allMatch { Character.isWhitespace(it) }

/** 글자(코드 포인트) 단위로 쪼갠다. 이모지 같은 서로게이트 쌍이 반으로 갈라지지 않게. */
internal fun lettersOf(text: String): List<String> =
    text.codePoints().toArray().map { String(Character.toChars(it)) }

/**
 * 흘러오는 글자를 문장 단위로 끊는다.
 *
 * 마침표만 보고 바로 자르면 `3.14` 나 `?!` 를 잘못 나눈다. 종결 부호 **뒤에 공백이 왔을 때만**
 * 앞 문장을 확정하고, 끝나면 남은 꼬리를 마지막 문장으로 낸다.
 */
internal class DialogueSentenceBuffer {
    private val text = StringBuilder()
    /** 마지막 비공백 글자가 종결 부호였는가. 매번 전체를 다시 훑지 않으려고 기억한다. */
    private var waitingForBoundaryWhitespace = false

    val current: String get() = text.toString()

    fun append(chunk: String): List<String> {
        if (chunk.isEmpty()) return emptyList()
        val sentences = mutableListOf<String>()
        for (letter in lettersOf(chunk)) {
            val blank = isWhitespaceLetter(letter)
            if (blank && waitingForBoundaryWhitespace) {
                text.toString().trim().takeIf { it.isNotEmpty() }?.let(sentences::add)
                text.setLength(0)
                waitingForBoundaryWhitespace = false
                continue
            }
            // 문장 사이의 여러 공백을 새 말풍선 앞에 남기지 않는다.
            if (blank && text.isEmpty()) continue
            text.append(letter)
            if (letter in SENTENCE_ENDERS) waitingForBoundaryWhitespace = true
            else if (!blank) waitingForBoundaryWhitespace = false // `3.14` 는 경계가 아니다.
        }
        return sentences
    }

    fun finish(): List<String> {
        val tail = text.toString().trim()
        reset()
        return if (tail.isEmpty()) emptyList() else listOf(tail)
    }

    fun reset() {
        text.setLength(0)
        waitingForBoundaryWhitespace = false
    }
}

/** 텍스트 하나를 화면 말풍선 기준 문장 배열로. 정본과 화면에 붙인 문장을 대조할 때 쓴다. */
internal fun sentencesIn(whole: String): List<String> {
    val buffer = DialogueSentenceBuffer()
    return buffer.append(whole) + buffer.finish()
}

/**
 * 한 턴에서 화면에 붙인 문장을 **줄 id 로** 추적한다.
 *
 * 개수나 목록 끝 위치로 추측하지 않는다 — 그 사이 다른 줄(행동 카드 등)이 끼면 엉뚱한 줄을
 * 지운다. 예전 안드로이드의 `removeAt(replyStart)` 반복이 바로 그 추측이었다.
 */
internal class DialogueSubtitleTurn {
    data class Shown(val id: Long, val text: String)
    data class Reconciliation(val removeIds: List<Long>, val appendTexts: List<String>)

    private val buffer = DialogueSentenceBuffer()
    private val shown = mutableListOf<Shown>()

    val current: String get() = buffer.current
    val displayed: List<Shown> get() = shown.toList()

    fun append(letters: String): List<String> = buffer.append(letters)
    fun finish(): List<String> = buffer.finish()
    fun recordDisplayed(id: Long, text: String) { shown += Shown(id, text) }

    /** 정본과 같으면 아무것도 안 바꾼다. 다르면 **이번 턴에 붙인 줄만** 지우고 정본을 붙인다. */
    fun reconciliation(committed: List<String>): Reconciliation =
        if (shown.map { it.text } == committed) Reconciliation(emptyList(), emptyList())
        else Reconciliation(shown.map { it.id }, committed)

    /** 버릴 때. 지울 줄 id 를 돌려주고 상태를 비운다. */
    fun cancel(): List<Long> = shown.map { it.id }.also { reset() }

    /** 정본과 맞춘 뒤 추적만 비운다. 붙인 줄은 그대로 둔다. */
    fun complete() = reset()

    private fun reset() {
        buffer.reset()
        shown.clear()
    }
}

/** 글자 노출 간격. 페이서와 테스트가 같은 규칙을 쓴다(iOS `DialoguePacing`, 웹 같은 이름). */
internal object DialoguePacing {
    /** 문장 끝에서 한 박자 쉬는 시간(초). */
    const val SENTENCE_PAUSE = 0.35

    fun revealInterval(after: String, next: String?, inputFinished: Boolean, charactersPerSecond: Double): Double {
        val ordinary = if (charactersPerSecond > 0) 1.0 / charactersPerSecond else 0.0
        if (after !in SENTENCE_ENDERS) return ordinary
        // `?!` 같은 연속 부호는 마지막 부호에서 한 번만 쉬고, `3.14` 처럼 바로 글자가 이어지면
        // 경계로 보지 않는다. 다음 글자가 아직 안 왔으면 입력이 끝났을 때만 경계로 친다.
        val confirmed = if (next != null) isWhitespaceLetter(next) && next !in SENTENCE_ENDERS else inputFinished
        return ordinary + if (confirmed) SENTENCE_PAUSE else 0.0
    }

    fun awaitsBoundaryConfirmation(after: String, next: String?, inputFinished: Boolean): Boolean =
        after in SENTENCE_ENDERS && next == null && !inputFinished

    fun confirmedPause(next: String): Double = if (isWhitespaceLetter(next)) SENTENCE_PAUSE else 0.0
}

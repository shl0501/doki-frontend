package com.dokilabs.android.call

import com.dokilabs.android.data.VoiceGateConfig

/**
 * 말이 시작되고 끝나는 때를 스스로 판정해 **받아쓰기 구간을 여닫는다.** iOS `VoiceGate.swift` 이식.
 *
 * 예전 설계(사람이 버튼으로 구간을 여닫기)의 근거는 옳았다 — 늘 받아쓰면 옆사람 말이나 TV
 * 소리가 한 턴을 먹고, 요금도 통화 시간만큼 나간다. 이 판정기는 그 우려를 버리지 않고
 * **누르는 손가락만 대신한다**: 구간은 여전히 실제 발화 동안에만 열리고, 소음뿐이던 구간은
 * 빈 자막으로 끝나 전송되지 않는다.
 *
 * ## 재는 사람은 따로 있다
 *
 * 크기는 WebRTC 녹음 콜백이 오디오 스레드에서 재어 [MicLevel] 에 남긴다. 여기서는 0.1초마다
 * 그 창의 최대값을 받아 **문턱과 시간만 따진다.** 그래서 이 클래스는 안드로이드에 기대지 않는
 * 순수 상태 기계이고, 시각도 바깥에서 받는다 — JVM 단위 테스트로 그대로 돌린다.
 *
 * ## 여닫이가 비대칭인 이유
 *
 * 열 때는 즉시, 닫을 때는 [SILENCE_TO_CLOSE] 를 기다린다. 말에는 단어 사이 빈틈이 있어서
 * 대칭으로 하면 문장 하나가 여러 토막으로 잘린다.
 *
 * 문턱·시간 값은 iOS 와 **같은 숫자**다. 크기 단위도 같은 int16 RMS 라서 그대로 옮겼다.
 * 서버 설정(`voice.gate`)이 있으면 [config] 로 받아 쓰고, 없는 필드는 아래 상수 그대로다.
 */
class VoiceGate(private val config: VoiceGateConfig = VoiceGateConfig.DEFAULT) {

    /** 지금 받아쓰기 구간이 열려 있는가. */
    var open = false
        private set

    /** 음소거. 켜면 열린 구간을 닫고 더는 열지 않는다. */
    var muted = false
        private set

    /** 판정이 돌고 있는가(iOS 의 타이머가 살아 있는가). */
    var running = false
        private set

    /** 구간을 열어야 할 때. `setDictating(true)` 를 부르는 자리다. */
    var onOpen: (() -> Unit)? = null

    /** 구간을 닫아야 할 때. 확정 자막은 그 뒤 ctrl 채널로 온다. */
    var onClose: (() -> Unit)? = null

    private var openedAt = 0.0
    private var lastLoudAt = 0.0

    /**
     * 닫혀 있을 때만 갱신하는 입력 소음 바닥(int16 RMS).
     * 고정 RMS 하나만 쓰면 조용한 방에서는 작은 목소리를 놓치고, 시끄러운 방에서는 잡음을
     * 발화로 오인한다.
     */
    var noiseFloor = config.initialNoiseFloor
        private set

    /** 통화가 열릴 때 부른다. */
    fun start() {
        running = true
    }

    /** 통화가 닫힐 때 부른다. 열려 있던 구간은 닫고 나간다. */
    fun stop() {
        running = false
        if (open) close()
    }

    fun setMuted(value: Boolean) {
        muted = value
        if (value && open) close()
    }

    /**
     * 한 번 판정한다. 0.1초마다 부른다.
     *
     * @param peak 지난 창의 최대 입력 크기(int16 RMS)
     * @param now 단조 시계(초)
     * @param characterSpeaking 캐릭터 목소리가 지금 나오고 있는가(나올 참인가)
     */
    fun step(peak: Double, now: Double, characterSpeaking: Boolean) {
        if (!running || muted) return

        // 발화가 닫혀 있을 때만 소음 바닥을 천천히 따라간다. 말소리 봉우리를
        // 바닥으로 학습하지 않도록 큰 입력은 업데이트에서 제외한다.
        if (!open && peak > 0 && peak < maxOf(config.openLevel, noiseFloor * 2.4)) {
            noiseFloor = noiseFloor * 0.92 + peak * 0.08
        }

        // 시작 문턱과 종료 문턱을 다르게 두는 hysteresis. 캐릭터 음성이 재생
        // 중일 때는 에코가 사용자 발화로 열리지 않도록 시작 문턱만 높인다.
        // **이미 열려 있으면 올리지 않는다** — 끼어들기는 살아 있어야 한다.
        val threshold = when {
            open -> adaptiveClose()
            characterSpeaking -> maxOf(config.openLevelWhileCharacterSpeaks, adaptiveOpen())
            else -> adaptiveOpen()
        }

        if (peak >= threshold) lastLoudAt = now

        if (!open) {
            if (peak < threshold) return
            openedAt = now
            lastLoudAt = now
            open = true
            onOpen?.invoke()
            return
        }

        if (now - openedAt >= config.maxSpeechSec) {
            close()
        } else if (peak < threshold && now - lastLoudAt >= config.silenceToCloseSec) {
            // 짧은 잡음이었으면 조용히 닫는다. 서버는 빈 자막을 줄 것이고,
            // 빈 자막은 전송되지 않는다 — 소음이 한 턴을 먹지 않는 자리다.
            close()
        }
    }

    /** 방금 닫힌 구간이 전송할 만한 길이였는가. 확정 자막이 왔을 때 호출부가 본다. */
    // 첫 측정도 100ms 음량 창이다. 시점 차이만 재면 짧은 답변을 100ms 덜 센다.
    fun lastSpeechWasLongEnough(): Boolean =
        lastLoudAt - openedAt + TICK_MS / 1000.0 + 0.000001 >= config.minSpeechSec

    private fun adaptiveOpen() = minOf(1800.0, maxOf(config.openLevel, noiseFloor * 2.0))
    private fun adaptiveClose() = minOf(1400.0, maxOf(config.openLevel * 0.75, noiseFloor * 1.25))

    private fun close() {
        open = false
        onClose?.invoke()
    }

    companion object {
        // 크기 단위는 int16 RMS 다. 무음 바닥은 100 밑이고 말소리는 2000~8000 언저리라,
        // 그 사이 넉넉한 곳에 둔다(iOS 와 같은 값). [VoiceGateConfig] 의 기본값과 같아야 한다.

        /** 조용한 환경에서 문을 여는 최소 크기. 실제 문턱은 주변 소음에 맞춰 올라간다. */
        const val OPEN_LEVEL = 380.0

        /**
         * **캐릭터가 말하는 동안** 문을 여는 크기. 스피커 잔향이 마이크로 돌아와 문을 열면
         * 캐릭터의 말이 사용자 발화로 둔갑한다. 에코 제거(AEC)가 걸러 주지만 완전하지 않아
         * 한 겹 더 둔다.
         */
        const val OPEN_LEVEL_WHILE_CHARACTER_SPEAKS = 1800.0

        /** 이만큼 조용하면 말이 끝난 것으로 본다(초). */
        const val SILENCE_TO_CLOSE = 1.0

        /** 이보다 짧게 끝난 구간은 열렸던 적이 없던 것으로 친다 — 기침·부딪힘. "응"은 살린다. */
        const val MIN_SPEECH = 0.20

        /** 한 구간의 상한. 받아쓰기가 끝없이 도는 것을 막는다. */
        const val MAX_SPEECH = 45.0

        /** 판정 주기(밀리초). */
        const val TICK_MS = 100L

        const val INITIAL_NOISE_FLOOR = 180.0
    }
}

/**
 * 확정 자막을 어떻게 처리할지(iOS `autoSendDictation`).
 *
 * 보내지 않는 경우가 셋이다.
 *
 *     빈 자막          소음뿐이던 구간이다. 오류가 아니므로 조용히 넘긴다
 *     너무 짧은 구간    기침·부딪힘. 결과는 지우지 않고 남긴다
 *     치던 글이 있음    반쯤 쓴 문장이 제멋대로 나가면 안 된다 — 뒤에 붙여만 둔다
 */
sealed interface DictationAction {
    /** 아무것도 하지 않는다. */
    data object Ignore : DictationAction

    /** 받아쓴 글을 그대로 한 턴으로 보낸다. 기존 전송 경로를 탄다. */
    data class Send(val text: String) : DictationAction

    /** 치던 글 뒤에 붙여 입력창에 둔다. */
    data class Append(val draft: String) : DictationAction
}

fun decideDictation(dictated: String, longEnough: Boolean, draft: String): DictationAction {
    val said = dictated.trim()
    if (said.isEmpty()) return DictationAction.Ignore
    if (!longEnough) return DictationAction.Ignore
    val base = draft.trim()
    if (base.isNotEmpty()) return DictationAction.Append("$base $said")
    return DictationAction.Send(said)
}

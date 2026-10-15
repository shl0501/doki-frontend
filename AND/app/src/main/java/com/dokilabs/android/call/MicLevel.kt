package com.dokilabs.android.call

import com.dokilabs.android.data.LocaleStore
import org.json.JSONObject
import java.util.concurrent.atomic.AtomicLong

/**
 * 마이크로 들어오는 소리의 크기. iOS `MicActivity.swift` 이식.
 *
 * 쓰는 쪽은 WebRTC 의 녹음 스레드(`SamplesReadyCallback`)다. 거기서 오래 붙잡으면 소리가
 * 끊기므로 오가는 것은 원자 정수 하나뿐이고, 문턱 판단은 읽는 쪽([VoiceGate])이 한다.
 *
 * ## 왜 "최근 최대값" 인가
 *
 * 마지막 값 하나만 남기면 읽는 주기(0.1초) 사이에 지나간 봉우리를 놓친다. 말은 짧은
 * 봉우리로 시작하는 일이 잦아서, 그 한 번을 놓치면 문이 늦게 열린다. 그래서 **읽을 때
 * 비우는 최대값**으로 둔다.
 *
 * ## iOS 와 다른 점
 *
 * iOS 는 WebRTC 가 녹음을 켜기 전에도 들으려고 캡처 엔진을 따로 돌린다(`beginMonitoring`).
 * 안드로이드는 WebRTC 녹음 원본을 콜백으로 받는다. 따로 녹음기를 세우면 마이크를 두고 서로
 * 다툰다. 대신 **송신 트랙을 통화 내내 켜 둬야 한다** — 트랙이 전부 꺼지면 WebRTC 가 녹음을
 * 멈추고 이 콜백도 끊긴다(예전에 트랙을 꺼 둔 채 시작해서 판정기가 영영 열리지 않았다).
 */
object MicLevel {
    private val peak = AtomicLong(0)
    private val frames = AtomicLong(0)

    /** 마지막으로 잰 크기(int16 RMS). 진단 표시용 — 판정은 [drainPeak] 로 한다. */
    @Volatile var lastRms: Double = 0.0
        private set

    /** 녹음 스레드에서 부른다. 정수 비교와 저장뿐이다. */
    fun note(rms: Double) {
        frames.incrementAndGet()
        lastRms = rms
        val v = rms.coerceAtLeast(0.0).toLong()
        // 경합해도 손해가 없다 — 둘 다 크면 둘 중 하나가 남고, 다음 창에서 또 잰다.
        if (v > peak.get()) peak.set(v)
    }

    /** 지난 창에서 가장 컸던 소리(int16 RMS). 읽으면 창이 새로 시작한다. */
    fun drainPeak(): Double = peak.getAndSet(0).toDouble()

    /** 콜백이 돌기는 하는가. 0 이면 회선이 아직 안 섰거나 녹음 경로가 죽은 것이다. */
    val frameCount: Long get() = frames.get()
}

/**
 * 16비트 little-endian PCM 의 RMS(int16 눈금). 첫 채널만 본다.
 *
 * 전부 볼 필요 없다. 16 샘플마다 하나면 크기는 충분히 나온다(iOS `noteInputLevel` 과 같다).
 * 할당 없이 바이트 배열을 그대로 읽는다 — 녹음 스레드에서 돈다.
 */
fun pcm16Rms(data: ByteArray, channels: Int = 1, stride: Int = 16): Double {
    val frameBytes = 2 * channels.coerceAtLeast(1)
    val count = data.size / frameBytes
    if (count == 0) return 0.0
    var sum = 0.0
    var n = 0
    var i = 0
    while (i < count) {
        val offset = i * frameBytes
        val sample = ((data[offset + 1].toInt() shl 8) or (data[offset].toInt() and 0xFF)).toShort()
        val v = sample.toDouble()
        sum += v * v
        n += 1
        i += stride
    }
    return if (n == 0) 0.0 else kotlin.math.sqrt(sum / n)
}

/**
 * 게이트웨이가 ctrl 채널로 보내는 받아쓰기 소식(iOS `RtcVoiceSession` 의 데이터 채널 델리게이트).
 *
 *     {"event":"asr","text":"아까 네가 말한","final":false}
 *     {"event":"asr_error","code":"transcription_failed","message":"…","final":true}
 *
 * `final` 이 오면 그 문장으로 확정한다. 그전까지는 말하는 동안 자라는 중간 결과다.
 * 그 밖의 소식(`hello` 등)은 받아쓰기와 무관하므로 null 이다.
 */
sealed interface AsrEvent {
    data class Transcript(val text: String, val isFinal: Boolean, val review: Boolean = false) : AsrEvent

    /**
     * 게이트웨이는 공급사 오류 전문 대신 화면에 보여도 되는 문장만 보낸다. 실패를 빈 자막으로
     * 취급하면 판정기가 계속 새 구간을 열어 같은 요청을 반복하므로 따로 올린다.
     */
    data class Failed(val message: String) : AsrEvent
}

val ASR_ERROR_FALLBACK: String get() = LocaleStore.text("음성을 글로 바꾸지 못했어요.", "Couldn't turn your voice into text.")

fun parseAsrEvent(raw: String): AsrEvent? {
    val obj = runCatching { JSONObject(raw) }.getOrNull() ?: return null
    return when (obj.optString("event")) {
        "asr_error" -> AsrEvent.Failed(
            obj.optString("message").takeIf { it.isNotBlank() && !obj.isNull("message") } ?: ASR_ERROR_FALLBACK,
        )
        "asr" -> AsrEvent.Transcript(
            text = if (obj.isNull("text")) "" else obj.optString("text"),
            isFinal = obj.optBoolean("final", false),
            review = obj.optBoolean("review", false),
        )
        else -> null
    }
}

/** 받아쓰기 구간을 여닫는 ctrl 메시지. 게이트웨이 `transport.py` 가 받는 그대로다. */
fun asrCtrlPayload(on: Boolean, language: String? = null): String =
    JSONObject().put("event", if (on) "asr_start" else "asr_stop").apply {
        if (on && !language.isNullOrBlank()) put("language", language)
    }.toString()

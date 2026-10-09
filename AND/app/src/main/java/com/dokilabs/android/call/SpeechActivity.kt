package com.dokilabs.android.call

import android.media.AudioDeviceInfo
import java.nio.ByteBuffer

/**
 * "캐릭터 목소리가 지금 실제로 나오고 있는가". iOS `SpeechActivity.swift`, 웹 `speechActivity.ts` 이식.
 *
 * 예전 안드로이드는 게이트웨이 `/api/sessions` 의 busy 를 0.4초마다 물었다. 그만큼 늦게 알고,
 * 물음이 실패하면 '안 말한다'로 쳐서 스피커 잔향이 사용자 발화로 둔갑했다. 이제는 **내려오는
 * 소리를 직접 잰다** — 원격 오디오 트랙에 싱크를 달아 디코딩된 PCM 의 크기를 본다.
 *
 * - **열 때는 즉시, 닫을 때는 250ms 기다린다.** 말에는 단어 사이 빈틈이 있다.
 * - **expectSoon**: 발화를 요청하는 건 앱 자신이라 곧 말이 나올 걸 안다. 요청하는 순간 8초
 *   창을 열어 두고, 소리가 실제로 오면 그때부터는 소리를 따른다.
 * - **silence**: 끼어들기. 기대 창까지 즉시 닫는다.
 *
 * 쓰는 쪽은 WebRTC 오디오 스레드, 읽는 쪽은 메인 스레드다. 오가는 것은 volatile 값 몇 개뿐이다.
 */
class SpeechActivity(
    private val threshold: Double = RMS_THRESHOLD,
    private val hangoverMs: Long = HANGOVER_MS,
    private val expectWindowMs: Long = EXPECT_WINDOW_MS,
    private val clock: () -> Long = { System.nanoTime() / 1_000_000 },
) {
    companion object {
        /** 소리로 치는 최소 크기(정규화 RMS, 0~1). 웹 `SPEECH_RMS_THRESHOLD` 와 같다. */
        const val RMS_THRESHOLD = 0.012
        /** 조용해진 뒤 이만큼은 계속 말하는 중으로 본다. 웹 `SPEECH_HANGOVER_MS`. */
        const val HANGOVER_MS = 250L
        /** 발화를 요청한 뒤 소리가 오기를 기다리는 창. 웹 `SPEECH_EXPECT_WINDOW_MS`. */
        const val EXPECT_WINDOW_MS = 8_000L
        private const val NEVER = Long.MIN_VALUE / 4
    }

    @Volatile private var lastLoudAt = NEVER
    @Volatile private var expectFrom = NEVER
    @Volatile private var expectUntil = NEVER

    /** 마지막으로 잰 재생 크기. 진단 표시용. */
    @Volatile var lastLevel: Double = 0.0
        private set

    /** 오디오 스레드에서 부른다. */
    fun noteLevel(rms: Double) {
        lastLevel = rms
        if (rms > threshold) lastLoudAt = clock()
    }

    /** 곧 말이 나온다. 발화를 요청할 때 부른다. */
    fun expectSoon() {
        val now = clock()
        expectFrom = now
        expectUntil = now + expectWindowMs
    }

    /** 끼어들기 — 지금 즉시 말이 끝난 것으로 한다. */
    fun silence() {
        lastLoudAt = NEVER
        expectUntil = NEVER
        lastLevel = 0.0
    }

    val isSpeaking: Boolean
        get() {
            val now = clock()
            val loud = lastLoudAt
            if (loud != NEVER && now - loud < hangoverMs) return true
            // 요청은 해 뒀는데 아직 소리가 안 왔다. 그 사이에도 말하는 중으로 둔다.
            return now < expectUntil && loud <= expectFrom
        }
}

/**
 * 16비트 PCM 의 정규화 RMS(0~1). 첫 채널만, 16 샘플마다 하나씩 본다 — 오디오 스레드에서 10ms
 * 마다 돈다. 절대 위치로 읽어 버퍼의 position 을 건드리지 않는다(WebRTC 가 같은 버퍼를 다시 쓴다).
 */
fun pcm16RmsNormalized(data: ByteBuffer, channels: Int, frames: Int, stride: Int = 16): Double {
    val frameBytes = 2 * channels.coerceAtLeast(1)
    val count = minOf(frames, (data.limit() - data.position()) / frameBytes)
    if (count <= 0) return 0.0
    val base = data.position()
    var sum = 0.0
    var n = 0
    var i = 0
    while (i < count) {
        val offset = base + i * frameBytes
        // WebRTC 는 네이티브(리틀 엔디언) 순서로 준다.
        val sample = ((data.get(offset + 1).toInt() shl 8) or (data.get(offset).toInt() and 0xFF)).toShort()
        val v = sample / 32768.0
        sum += v * v
        n += 1
        i += stride
    }
    return if (n == 0) 0.0 else kotlin.math.sqrt(sum / n)
}

/**
 * 통화 소리를 어디로 낼지. **꽂혀 있는 헤드셋이 있으면 그쪽**, 없으면 스피커다.
 *
 * 예전에는 늘 스피커로 돌렸다. 이어폰을 꽂고 있어도 소리가 스피커로 나가, 옆사람에게
 * 다 들리고 마이크는 그 소리를 도로 주웠다. 유선 → USB → 블루투스 순서다 — 유선이 꽂혀
 * 있다면 그게 지금 쓰려는 것이다(블루투스는 주머니 속에서 연결만 돼 있는 경우가 잦다).
 *
 * @return 고른 장치 종류. 후보에 아무것도 없으면 null.
 */
fun preferredCallDeviceType(available: Collection<Int>): Int? =
    CALL_DEVICE_PRIORITY.firstOrNull { it in available }

/** API 31 상수(TYPE_BLE_HEADSET = 26)는 숫자로 둔다 — minSdk 26 에서 이름으로 쓰면 린트가 막는다. */
private const val TYPE_BLE_HEADSET = 26

internal val CALL_DEVICE_PRIORITY = listOf(
    AudioDeviceInfo.TYPE_WIRED_HEADSET,
    AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
    AudioDeviceInfo.TYPE_USB_HEADSET,
    AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
    TYPE_BLE_HEADSET,
    AudioDeviceInfo.TYPE_BUILTIN_SPEAKER,
)

import {
  SPEECH_BUFFER_LEAD_MS,
  SPEECH_EXPECT_WINDOW_MS,
  SPEECH_HANGOVER_MS,
  SPEECH_RMS_THRESHOLD,
  SPEECH_TICK_MS,
  SPEECH_BRIDGE_POLL_MS,
} from '../../config/constants'
import { SPEECH_BRIDGE_POLL } from '../../config/env'
import { fetchRemainingSpeech } from './rtcVoiceSession'

/**
 * "지금 실제로 소리가 나고 있는가". iOS `SpeechActivity.swift` 이식.
 *
 * ### 왜 재는가
 * 클립 엔진이 **소리가 멎는 순간**(ON→OFF 엣지)에 감정 클립을 튼다. 답변 글자 수로
 * 추정하면 빗나가고, 그러면 클립이 말 도중에 끼어들거나 한참 뒤에 뜬다.
 *
 * ### 어떻게 재는가 (웹 기본 경로)
 * AnalyserNode 로 원격 스트림의 RMS 를 50ms 마다 잰다. iOS 는 오디오 장치를 파고들어야
 * 했지만 브라우저는 그래프 중간에 노드 하나만 끼우면 된다.
 *
 * ### 비대칭 히스테리시스
 * 말에는 단어 사이 빈틈이 있다. 그대로 따르면 입이 파닥거린다 —
 * **열 때는 즉시, 닫을 때는 250ms 기다린다.**
 *
 * ### expectSoon
 * 소리가 도착하기 전에 입을 연다. 발화를 요청하는 건 앱 자신이라 곧 말이 나올 걸
 * 미리 안다. 요청하는 순간 열어 두고(8초 창), 소리가 실제로 오면 그때부터는 소리를 따른다.
 *
 * ### bridge 폴링 (디버그 플래그)
 * iOS 는 다리에 남은 발화 시간을 물어 그 값으로 닫았다. 브라우저는 실제 소리를 재므로
 * 필요 없지만, iOS 와 판정을 맞춰 봐야 할 때를 위해 `VITE_SPEECH_BRIDGE_POLL=1` 뒤에 남겼다.
 *
 * ### 옵저버
 * `onTransition` 으로 ON/OFF 전환만 알린다. 폴링 루프를 화면마다 만들지 않게 하는 것이
 * 이 모듈의 존재 이유다.
 */
type TransitionListener = (speaking: boolean) => void

export class SpeechActivity {
  private analyser: AnalyserNode | null = null
  private buffer: Float32Array<ArrayBuffer> = new Float32Array(new ArrayBuffer(0))

  private lastLoudAt = 0
  private expectFrom = 0
  private expectUntil = 0
  /** 다리가 알려준 "소리가 끝나는 시각"(ms). 0 이면 모른다. */
  private endsAt = 0

  private speaking = false
  private tickTimer: number | null = null
  private bridgeTicks = 0
  private listeners = new Set<TransitionListener>()
  private clientId: string | null = null

  /** 그래프의 Analyser 를 물린다. 회선이 다시 열리면 다시 부른다. */
  attach(analyser: AnalyserNode | null, clientId: string | null): void {
    this.analyser = analyser
    this.clientId = clientId
    if (analyser) {
      this.buffer = new Float32Array(new ArrayBuffer(analyser.fftSize * 4))
    }
  }

  onTransition(listener: TransitionListener): () => void {
    this.listeners.add(listener)
    return () => {
      this.listeners.delete(listener)
    }
  }

  get isSpeaking(): boolean {
    return this.speaking
  }

  /** 곧 말이 나온다. 발화를 요청할 때 부른다. */
  expectSoon(windowMs = SPEECH_EXPECT_WINDOW_MS): void {
    const now = performance.now()
    this.endsAt = 0
    this.expectFrom = now
    this.expectUntil = now + windowMs
  }

  start(): void {
    if (this.tickTimer !== null) return
    this.tickTimer = window.setInterval(() => this.tick(), SPEECH_TICK_MS)
  }

  stop(): void {
    if (this.tickTimer !== null) {
      window.clearInterval(this.tickTimer)
      this.tickTimer = null
    }
    if (this.speaking) {
      this.speaking = false
      for (const listener of this.listeners) listener(false)
    }
  }

  /** 화면이 사라질 때. 구독까지 비워 죽은 콜백이 안 남게 한다. */
  detach(): void {
    this.stop()
    this.listeners.clear()
    this.analyser = null
    this.clientId = null
    this.lastLoudAt = 0
    this.expectFrom = 0
    this.expectUntil = 0
    this.endsAt = 0
  }

  private tick(): void {
    const now = performance.now()

    if (this.analyser) {
      this.analyser.getFloatTimeDomainData(this.buffer)
      let sum = 0
      for (let i = 0; i < this.buffer.length; i += 1) sum += this.buffer[i] * this.buffer[i]
      const rms = Math.sqrt(sum / Math.max(this.buffer.length, 1))
      if (rms > SPEECH_RMS_THRESHOLD) this.lastLoudAt = now
    }

    // iOS 패리티 옵션. 200ms 마다(=4틱) 다리에 남은 시간을 묻는다.
    if (SPEECH_BRIDGE_POLL && this.clientId) {
      this.bridgeTicks += 1
      if (this.bridgeTicks * SPEECH_TICK_MS >= SPEECH_BRIDGE_POLL_MS) {
        this.bridgeTicks = 0
        const clientId = this.clientId
        void fetchRemainingSpeech(clientId).then((remaining) => {
          if (remaining === null) return
          const at = performance.now()
          this.endsAt = remaining <= 0 ? at : at + remaining * 1000
        })
      }
    }

    const next = this.evaluate(now)
    if (next === this.speaking) return
    this.speaking = next
    for (const listener of this.listeners) listener(next)
  }

  private evaluate(now: number): boolean {
    // 끝나는 시각을 알면 그게 정본이다. 버퍼만큼 앞당겨 닫는다 —
    // 소리가 멎는 걸 듣고 닫으면 화면에서는 그만큼 늦게 닫힌다.
    if (this.endsAt !== 0) {
      return now + SPEECH_BUFFER_LEAD_MS < this.endsAt
    }

    if (this.lastLoudAt !== 0 && now - this.lastLoudAt < SPEECH_HANGOVER_MS) return true

    // 요청은 해 뒀는데 아직 소리가 안 왔다. 그 사이에도 입은 열어 둔다.
    if (now < this.expectUntil && this.lastLoudAt <= this.expectFrom) return true

    return false
  }
}

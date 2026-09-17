/**
 * 마이크 크기로 사용자의 발화 구간을 여닫는다. iOS `VoiceGate.swift` 와 같은 판정값을 쓴다.
 *
 * 브라우저 AnalyserNode 의 RMS 는 -1...1 float 이므로 iOS int16 RMS 문턱을 32767 로 나눴다.
 * 캐릭터가 말하는 동안에는 스피커 잔향이 사용자 말로 잡히지 않도록 시작 문턱만 높인다.
 */
export const VOICE_GATE_OPEN_RMS = 500 / 32767
export const VOICE_GATE_OPEN_RMS_WHILE_CHARACTER_SPEAKS = 1800 / 32767
export const VOICE_GATE_SILENCE_TO_CLOSE_MS = 1800
export const VOICE_GATE_MIN_SPEECH_MS = 350
export const VOICE_GATE_MAX_SPEECH_MS = 45_000
export const VOICE_GATE_TICK_MS = 100

export type VoiceGateTransition = 'open' | 'close' | null

/** 시간 판정만 떼어 둔 상태 기계. 브라우저 오디오 없이도 회귀 테스트할 수 있다. */
export class VoiceGateState {
  open = false
  muted = false

  private openedAt = 0
  private lastLoudAt = 0

  step(rms: number, now: number, characterSpeaking: boolean): VoiceGateTransition {
    if (this.muted) return null

    const threshold = this.open
      ? VOICE_GATE_OPEN_RMS
      : characterSpeaking
        ? VOICE_GATE_OPEN_RMS_WHILE_CHARACTER_SPEAKS
        : VOICE_GATE_OPEN_RMS

    if (rms >= threshold) this.lastLoudAt = now

    if (!this.open) {
      if (rms < threshold) return null
      this.openedAt = now
      this.lastLoudAt = now
      this.open = true
      return 'open'
    }

    if (now - this.openedAt >= VOICE_GATE_MAX_SPEECH_MS || now - this.lastLoudAt >= VOICE_GATE_SILENCE_TO_CLOSE_MS) {
      this.open = false
      return 'close'
    }
    return null
  }

  setMuted(value: boolean): VoiceGateTransition {
    this.muted = value
    if (!value || !this.open) return null
    this.open = false
    return 'close'
  }

  stop(): VoiceGateTransition {
    if (!this.open) return null
    this.open = false
    return 'close'
  }

  lastSpeechWasLongEnough(): boolean {
    return this.lastLoudAt - this.openedAt >= VOICE_GATE_MIN_SPEECH_MS
  }
}

/** AnalyserNode 를 0.1초마다 읽어 VoiceGateState 를 구동하는 통화 화면용 래퍼. */
export class VoiceGate {
  onOpen: (() => void) | null = null
  onClose: (() => void) | null = null

  private readonly state = new VoiceGateState()
  private readonly analyser: () => AnalyserNode | null
  private readonly characterSpeaking: () => boolean
  private samples = new Float32Array(new ArrayBuffer(0))
  private timer: number | null = null

  constructor(analyser: () => AnalyserNode | null, characterSpeaking: () => boolean) {
    this.analyser = analyser
    this.characterSpeaking = characterSpeaking
  }

  get open(): boolean {
    return this.state.open
  }

  get muted(): boolean {
    return this.state.muted
  }

  start(): void {
    if (this.timer !== null) return
    this.timer = window.setInterval(() => this.tick(), VOICE_GATE_TICK_MS)
  }

  stop(): void {
    if (this.timer !== null) {
      window.clearInterval(this.timer)
      this.timer = null
    }
    this.emit(this.state.stop())
  }

  setMuted(value: boolean): void {
    this.emit(this.state.setMuted(value))
  }

  lastSpeechWasLongEnough(): boolean {
    return this.state.lastSpeechWasLongEnough()
  }

  private tick(): void {
    const analyser = this.analyser()
    if (!analyser) return
    if (this.samples.length !== analyser.fftSize) {
      this.samples = new Float32Array(new ArrayBuffer(analyser.fftSize * Float32Array.BYTES_PER_ELEMENT))
    }
    analyser.getFloatTimeDomainData(this.samples)
    let sum = 0
    for (let i = 0; i < this.samples.length; i += 1) sum += this.samples[i] * this.samples[i]
    const rms = Math.sqrt(sum / Math.max(this.samples.length, 1))
    this.emit(this.state.step(rms, performance.now(), this.characterSpeaking()))
  }

  private emit(transition: VoiceGateTransition): void {
    if (transition === 'open') this.onOpen?.()
    if (transition === 'close') this.onClose?.()
  }
}

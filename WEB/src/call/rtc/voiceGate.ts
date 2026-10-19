/**
 * 마이크 크기로 사용자의 발화 구간을 여닫는다. iOS `VoiceGate.swift` 와 같은 판정값을 쓴다.
 *
 * 브라우저 AnalyserNode 의 RMS 는 -1...1 float 이므로 iOS int16 RMS 문턱을 32767 로 나눴다.
 * 캐릭터가 말하는 동안에는 스피커 잔향이 사용자 말로 잡히지 않도록 시작 문턱만 높인다.
 *
 * 판정값은 원격 설정 `voice.gate.web`(JSON, int16 문턱)을 읽는다. `voice.gate` 는 앱 전용이다.
 * 발화 종료 대기는 웹에서 최대 500ms 로 제한하고, 아래 나머지 상수는 설정의 폴백이다.
 */
import type { VoiceGateConfig } from '../../domain/remoteConfigValues.ts'

export const VOICE_GATE_OPEN_RMS = 500 / 32767
export const VOICE_GATE_OPEN_RMS_WHILE_CHARACTER_SPEAKS = 1800 / 32767
export const VOICE_GATE_SILENCE_TO_CLOSE_MS = 500
export const VOICE_GATE_COMPLETE_SENTENCE_CLOSE_MS = 350
export const VOICE_GATE_MIN_SPEECH_MS = 350
export const VOICE_GATE_MAX_SPEECH_MS = 45_000
export const VOICE_GATE_TICK_MS = 100
export const VOICE_GATE_NOISE_FLOOR_RMS = 180 / 32767

export const VOICE_GATE_DEFAULT_CONFIG: VoiceGateConfig = {
  openRms: VOICE_GATE_OPEN_RMS,
  openRmsWhileCharacterSpeaks: VOICE_GATE_OPEN_RMS_WHILE_CHARACTER_SPEAKS,
  silenceToCloseMs: VOICE_GATE_SILENCE_TO_CLOSE_MS,
  minSpeechMs: VOICE_GATE_MIN_SPEECH_MS,
  maxSpeechMs: VOICE_GATE_MAX_SPEECH_MS,
  noiseFloorRms: VOICE_GATE_NOISE_FLOOR_RMS,
}

export type VoiceGateTransition = 'open' | 'close' | null

/** Streaming STT punctuation is a hint, never a final transcript. */
export function hasCompleteSentenceHint(text: string): boolean {
  const trimmed = text.trim()
  const contentLength = [...trimmed].filter((char) => /[\p{L}\p{N}]/u.test(char)).length
  return contentLength >= 4 && /[.!?。！？]["'”’）)]?$/u.test(trimmed)
}

/** 시간 판정만 떼어 둔 상태 기계. 브라우저 오디오 없이도 회귀 테스트할 수 있다. */
export class VoiceGateState {
  open = false
  muted = false

  private openedAt = 0
  private lastLoudAt = 0
  private completionHint = false
  private openedDuringCharacterSpeech = false
  private noiseFloor: number
  private readonly config: VoiceGateConfig

  constructor(config: VoiceGateConfig = VOICE_GATE_DEFAULT_CONFIG) {
    this.config = config
    this.noiseFloor = config.noiseFloorRms
  }

  step(rms: number, now: number, characterSpeaking: boolean): VoiceGateTransition {
    if (this.muted) return null

    const { openRms, openRmsWhileCharacterSpeaks } = this.config
    if (!this.open && rms > 0 && rms < Math.max(openRms, this.noiseFloor * 2.4)) {
      this.noiseFloor = this.noiseFloor * 0.92 + rms * 0.08
    }
    const adaptiveOpen = Math.min(1800 / 32767, Math.max(openRms, this.noiseFloor * 2))
    const adaptiveClose = Math.min(1400 / 32767, Math.max(openRms * 0.75, this.noiseFloor * 1.25))
    const threshold = this.open ? adaptiveClose : characterSpeaking ? Math.max(openRmsWhileCharacterSpeaks, adaptiveOpen) : adaptiveOpen

    if (rms >= threshold) this.lastLoudAt = now

    if (!this.open) {
      if (rms < threshold) return null
      this.openedAt = now
      this.lastLoudAt = now
      this.completionHint = false
      this.openedDuringCharacterSpeech = characterSpeaking
      this.open = true
      return 'open'
    }

    const fastClose = this.completionHint && !this.openedDuringCharacterSpeech && !characterSpeaking && this.lastSpeechWasLongEnough()
    const silenceToCloseMs = Math.min(
      this.config.silenceToCloseMs,
      fastClose ? VOICE_GATE_COMPLETE_SENTENCE_CLOSE_MS : VOICE_GATE_SILENCE_TO_CLOSE_MS,
    )
    if (now - this.openedAt >= this.config.maxSpeechMs || now - this.lastLoudAt >= silenceToCloseMs) {
      this.open = false
      this.completionHint = false
      return 'close'
    }
    return null
  }

  setMuted(value: boolean): VoiceGateTransition {
    this.muted = value
    if (!value || !this.open) return null
    this.open = false
    this.completionHint = false
    return 'close'
  }

  stop(): VoiceGateTransition {
    if (!this.open) return null
    this.open = false
    this.completionHint = false
    return 'close'
  }

  setCompletionHint(text: string): void {
    if (this.open) this.completionHint = hasCompleteSentenceHint(text)
  }

  lastSpeechWasLongEnough(): boolean {
    // 첫 측정 창도 발화 길이에 포함한다. 조용히 기다린 시간은 포함하지 않는다.
    return this.lastLoudAt - this.openedAt + VOICE_GATE_TICK_MS >= this.config.minSpeechMs
  }
}

/** AnalyserNode 를 0.1초마다 읽어 VoiceGateState 를 구동하는 통화 화면용 래퍼. */
export class VoiceGate {
  onOpen: (() => void) | null = null
  onClose: (() => void) | null = null

  private readonly state: VoiceGateState
  private readonly analyser: () => AnalyserNode | null
  private readonly characterSpeaking: () => boolean
  private samples = new Float32Array(new ArrayBuffer(0))
  private timer: number | null = null

  constructor(
    analyser: () => AnalyserNode | null,
    characterSpeaking: () => boolean,
    config: VoiceGateConfig = VOICE_GATE_DEFAULT_CONFIG,
  ) {
    this.state = new VoiceGateState(config)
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

  setCompletionHint(text: string): void {
    this.state.setCompletionHint(text)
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

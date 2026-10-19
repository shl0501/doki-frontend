import assert from 'node:assert/strict'
import test from 'node:test'
import { parseVoiceGateConfig } from '../../domain/remoteConfigValues.ts'
import {
  VOICE_GATE_DEFAULT_CONFIG,
  VOICE_GATE_COMPLETE_SENTENCE_CLOSE_MS,
  VOICE_GATE_MAX_SPEECH_MS,
  VOICE_GATE_OPEN_RMS,
  VOICE_GATE_OPEN_RMS_WHILE_CHARACTER_SPEAKS,
  VOICE_GATE_SILENCE_TO_CLOSE_MS,
  VoiceGateState,
  hasCompleteSentenceHint,
} from './voiceGate.ts'

test('말이 들리면 열고 0.5초 침묵 뒤 닫는다', () => {
  const gate = new VoiceGateState()
  assert.equal(gate.step(VOICE_GATE_OPEN_RMS, 1_000, false), 'open')
  assert.equal(gate.step(0, 1_000 + VOICE_GATE_SILENCE_TO_CLOSE_MS - 1, false), null)
  assert.equal(gate.step(0, 1_000 + VOICE_GATE_SILENCE_TO_CLOSE_MS, false), 'close')
})

test('캐릭터가 말할 때는 더 큰 소리만 새 구간을 연다', () => {
  const gate = new VoiceGateState()
  assert.equal(gate.step(VOICE_GATE_OPEN_RMS, 1_000, true), null)
  assert.equal(gate.step(VOICE_GATE_OPEN_RMS_WHILE_CHARACTER_SPEAKS, 1_100, true), 'open')
})

test('열린 뒤에는 낮은 기본 문턱으로 끼어들기를 이어 간다', () => {
  const gate = new VoiceGateState()
  assert.equal(gate.step(VOICE_GATE_OPEN_RMS_WHILE_CHARACTER_SPEAKS, 1_000, true), 'open')
  assert.equal(gate.step(VOICE_GATE_OPEN_RMS, 2_000, true), null)
  assert.equal(gate.step(0, 2_000 + VOICE_GATE_SILENCE_TO_CLOSE_MS - 1, true), null)
})

test('음소거와 45초 상한은 열린 구간을 닫는다', () => {
  const muted = new VoiceGateState()
  assert.equal(muted.step(VOICE_GATE_OPEN_RMS, 1_000, false), 'open')
  assert.equal(muted.setMuted(true), 'close')
  assert.equal(muted.step(1, 2_000, false), null)

  const capped = new VoiceGateState()
  assert.equal(capped.step(VOICE_GATE_OPEN_RMS, 1_000, false), 'open')
  assert.equal(capped.step(VOICE_GATE_OPEN_RMS, 1_000 + VOICE_GATE_MAX_SPEECH_MS, false), 'close')
})

test('마지막으로 충분히 크게 말한 구간이 0.35초 이상인지 기억한다', () => {
  const short = new VoiceGateState()
  short.step(VOICE_GATE_OPEN_RMS, 1_000, false)
  short.step(VOICE_GATE_OPEN_RMS, 1_249, false)
  assert.equal(short.lastSpeechWasLongEnough(), false)

  const enough = new VoiceGateState()
  enough.step(VOICE_GATE_OPEN_RMS, 1_000, false)
  enough.step(VOICE_GATE_OPEN_RMS, 1_250, false)
  assert.equal(enough.lastSpeechWasLongEnough(), true)
})

test('원격 설정(voice.gate.web)으로 받은 판정값을 쓴다', () => {
  const config = {
    openRms: 380 / 32767,
    openRmsWhileCharacterSpeaks: 1800 / 32767,
    silenceToCloseMs: 1000,
    minSpeechMs: 200,
    maxSpeechMs: 45_000,
    noiseFloorRms: 180 / 32767,
  }
  const gate = new VoiceGateState(config)
  assert.equal(gate.step(400 / 32767, 1_000, false), 'open')
  gate.step(400 / 32767, 1_200, false)
  assert.equal(gate.lastSpeechWasLongEnough(), true)
  assert.equal(gate.step(0, 1_699, false), null)
  assert.equal(gate.step(0, 1_700, false), 'close')
})

test('서버가 심은 1.8초 값보다 웹 발화 종료 상한을 우선한다', () => {
  const seeded = '{"open_level":500,"open_level_speaking":1800,"silence_close_ms":1800,"min_speech_ms":350,"max_speech_ms":45000}'
  const config = parseVoiceGateConfig(seeded, VOICE_GATE_DEFAULT_CONFIG)
  const gate = new VoiceGateState(config)
  gate.step(VOICE_GATE_OPEN_RMS, 1000, false)
  gate.step(VOICE_GATE_OPEN_RMS, 1400, false)
  assert.equal(gate.step(0, 1900, false), 'close')
})


test('0.1초 간격의 짧은 답변은 첫 판정도 세고, 한 번의 잡음은 버린다', () => {
  const answer = new VoiceGateState()
  for (const now of [1000, 1100, 1200, 1300]) answer.step(VOICE_GATE_OPEN_RMS, now, false)
  answer.step(0, 3100, false)
  assert.equal(answer.lastSpeechWasLongEnough(), true)
  const noise = new VoiceGateState()
  noise.step(VOICE_GATE_OPEN_RMS, 1000, false)
  noise.step(0, 2800, false)
  assert.equal(noise.lastSpeechWasLongEnough(), false)
})

test('주변 소음이 올라가면 새 발화를 여는 문턱을 올린다', () => {
  const gate = new VoiceGateState()
  for (let now = 1000; now < 4000; now += 100) {
    assert.equal(gate.step(450 / 32767, now, false), null)
  }
  assert.equal(gate.step(500 / 32767, 4000, false), null)
  assert.equal(gate.step(1200 / 32767, 4100, false), 'open')
})

test('streaming transcript with a clear sentence ending closes sooner', () => {
  const gate = new VoiceGateState()
  gate.step(VOICE_GATE_OPEN_RMS, 1000, false)
  gate.step(VOICE_GATE_OPEN_RMS, 1400, false)
  gate.setCompletionHint('오늘은 여기까지 할게요.')
  assert.equal(gate.step(0, 1400 + VOICE_GATE_COMPLETE_SENTENCE_CLOSE_MS - 1, false), null)
  assert.equal(gate.step(0, 1400 + VOICE_GATE_COMPLETE_SENTENCE_CLOSE_MS, false), 'close')
})

test('incomplete or overlapping speech retains the original silence window', () => {
  assert.equal(hasCompleteSentenceHint('네.'), false)
  const incomplete = new VoiceGateState()
  incomplete.step(VOICE_GATE_OPEN_RMS, 1000, false)
  incomplete.step(VOICE_GATE_OPEN_RMS, 1400, false)
  incomplete.setCompletionHint('오늘은 여기까지 할게요.')
  incomplete.setCompletionHint('오늘은 여기까지')
  assert.equal(incomplete.step(0, 1899, false), null)
  assert.equal(incomplete.step(0, 1900, false), 'close')

  const overlap = new VoiceGateState()
  overlap.step(VOICE_GATE_OPEN_RMS_WHILE_CHARACTER_SPEAKS, 1000, true)
  overlap.step(VOICE_GATE_OPEN_RMS, 1400, true)
  overlap.setCompletionHint('잠깐 제가 말할게요.')
  assert.equal(overlap.step(0, 1899, false), null)
  assert.equal(overlap.step(0, 1900, false), 'close')
})

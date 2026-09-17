import assert from 'node:assert/strict'
import test from 'node:test'
import {
  VOICE_GATE_MAX_SPEECH_MS,
  VOICE_GATE_OPEN_RMS,
  VOICE_GATE_OPEN_RMS_WHILE_CHARACTER_SPEAKS,
  VOICE_GATE_SILENCE_TO_CLOSE_MS,
  VoiceGateState,
} from './voiceGate.ts'

test('말이 들리면 열고 1.8초 침묵 뒤 닫는다', () => {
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
  short.step(VOICE_GATE_OPEN_RMS, 1_349, false)
  assert.equal(short.lastSpeechWasLongEnough(), false)

  const enough = new VoiceGateState()
  enough.step(VOICE_GATE_OPEN_RMS, 1_000, false)
  enough.step(VOICE_GATE_OPEN_RMS, 1_350, false)
  assert.equal(enough.lastSpeechWasLongEnough(), true)
})

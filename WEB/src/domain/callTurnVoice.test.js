import assert from 'node:assert/strict'
import test from 'node:test'

import { canReplay, replayAnchors, replaySource } from './callTurnVoice.ts'

const voice = (patch = {}) => ({ turnId: null, voiced: false, landed: false, ...patch })
const openGate = { isSending: false, isOpening: false, subtitlePresenting: false, speaking: false }

test('회선 턴은 원장(turnId)으로 다시 듣는다', () => {
  assert.deepEqual(replaySource(voice({ turnId: 't1', voiced: true, landed: true })), {
    kind: 'stream',
    turnId: 't1',
  })
})

test('아직 안 끝난 턴·소리 없는 턴·모르는 턴은 자리가 없다', () => {
  assert.equal(replaySource(voice({ turnId: 't3', voiced: true })), null) // landed 전
  assert.equal(replaySource(voice({ landed: true })), null) // 소리가 없었다
  assert.equal(replaySource(voice({ voiced: true, landed: true })), null) // 회선인데 turnId 를 못 받았다
  assert.equal(replaySource(undefined), null)
})

test('canReplay 는 지금 소리가 나는 모든 경우를 막는다', () => {
  const source = { kind: 'stream', turnId: 't1' }
  assert.equal(canReplay(source, openGate), true)
  assert.equal(canReplay(null, openGate), false)
  assert.equal(canReplay(source, { ...openGate, isSending: true }), false)
  assert.equal(canReplay(source, { ...openGate, isOpening: true }), false)
  assert.equal(canReplay(source, { ...openGate, subtitlePresenting: true }), false)
  assert.equal(canReplay(source, { ...openGate, speaking: true }), false)
})

test('버튼은 턴마다 마지막 캐릭터 문장에만 붙는다', () => {
  const anchors = replayAnchors([
    { id: 1, fromMe: true, turnKey: 1 },
    { id: 2, fromMe: false, turnKey: 1 },
    { id: 3, fromMe: false, turnKey: 1 },
    { id: 4, fromMe: true, turnKey: 2 },
    { id: 5, fromMe: false, turnKey: 2 },
  ])
  assert.deepEqual([...anchors].sort((a, b) => a - b), [3, 5])
})

test('사용자 발화와 흐르는 꼬리(-1)는 자리를 갖지 않는다', () => {
  const anchors = replayAnchors([
    { id: 1, fromMe: true, turnKey: 1 },
    { id: 2, fromMe: false, turnKey: 1 },
    { id: -2, fromMe: false, turnKey: -1 },
  ])
  assert.deepEqual([...anchors], [2])
})

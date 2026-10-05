import assert from 'node:assert/strict'
import test from 'node:test'
import { callConnectQueue } from './callConnectQueue.ts'

const clip = (clip_key, url) => ({ clip_key, url })

test('인사 → 대기 → 말하기 → 특별 행동 순서로, 중복과 빈 주소를 뺀다', () => {
  const clips = {
    character_id: 1,
    stage: 1,
    idle: { good: [clip('idle_good', 'i.mp4')], bad: [clip('idle_bad', 'ib.mp4')] },
    speaking: [clip('speaking', 's.mp4')],
    reaction: [clip('laugh_good', 'l.mp4'), clip('wave_hello', 'w.mp4'), clip('greet', '')],
    followup: [clip('pity', 'p.mp4')],
  }
  const actions = [
    { id: 1, label: 'a', icon: null, description: null, url: 'a.mp4' },
    { id: 2, label: 'b', icon: null, description: null, url: 'i.mp4' },
  ]
  assert.deepEqual(callConnectQueue(clips, actions), ['w.mp4', 'i.mp4', 's.mp4', 'a.mp4'])
})

test('잠긴 특별 행동은 받지 않는다', () => {
  const actions = [
    { id: 1, label: 'a', icon: null, description: null, url: 'a.mp4', locked: true },
    { id: 2, label: 'b', icon: null, description: null, url: 'b.mp4', locked: false },
  ]
  assert.deepEqual(callConnectQueue(null, actions), ['b.mp4'])
})

test('good 대기가 없으면 아무 무드나 쓴다', () => {
  const clips = { character_id: 1, stage: 1, idle: { bad: [clip('idle_bad', 'ib.mp4')] }, speaking: [], reaction: [], followup: [] }
  assert.deepEqual(callConnectQueue(clips, []), ['ib.mp4'])
})

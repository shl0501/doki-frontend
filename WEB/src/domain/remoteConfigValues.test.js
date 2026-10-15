import assert from 'node:assert/strict'
import test from 'node:test'

import {
  EXPLORE_PREFERRED_ORDER_FALLBACK,
  GIRLFRIEND_STAGE_FALLBACK,
  parseActionCategories,
  parseExplorePreferredOrder,
  parseGirlfriendStage,
  parseVoiceGateConfig,
} from './remoteConfigValues.ts'

test('game.girlfriend_stage — 값이 없거나 깨졌으면 3', () => {
  assert.equal(GIRLFRIEND_STAGE_FALLBACK, 3)
  assert.equal(parseGirlfriendStage(undefined), 3)
  assert.equal(parseGirlfriendStage(''), 3)
  assert.equal(parseGirlfriendStage('0'), 3)
  assert.equal(parseGirlfriendStage('-1'), 3)
  assert.equal(parseGirlfriendStage('abc'), 3)
  assert.equal(parseGirlfriendStage('3'), 3)
  assert.equal(parseGirlfriendStage(' 4 '), 4)
})

test('explore.preferred_order — "2,5,8" 을 읽고 깨진 항목은 건너뛴다', () => {
  assert.deepEqual(EXPLORE_PREFERRED_ORDER_FALLBACK, [2, 5, 8])
  assert.deepEqual(parseExplorePreferredOrder(undefined), [2, 5, 8])
  assert.deepEqual(parseExplorePreferredOrder('2,5,8'), [2, 5, 8])
  assert.deepEqual(parseExplorePreferredOrder(' 8, x, 2 ,2'), [8, 2])
  assert.deepEqual(parseExplorePreferredOrder(',,'), [2, 5, 8])
})

const fallback = {
  openRms: 0.5,
  openRmsWhileCharacterSpeaks: 0.6,
  silenceToCloseMs: 1800,
  minSpeechMs: 350,
  maxSpeechMs: 45000,
  noiseFloorRms: 180 / 32767,
}

test('voice.gate.web — int16 문턱을 float RMS 로 옮기고 시간값은 그대로 쓴다', () => {
  const config = parseVoiceGateConfig(
    '{"open_level":380,"open_level_speaking":1800,"silence_close_ms":1000,"min_speech_ms":200,"max_speech_ms":45000,"noise_floor":180}',
    fallback,
  )
  assert.equal(config.openRms, 380 / 32767)
  assert.equal(config.openRmsWhileCharacterSpeaks, 1800 / 32767)
  assert.equal(config.silenceToCloseMs, 1000)
  assert.equal(config.minSpeechMs, 200)
  assert.equal(config.maxSpeechMs, 45000)
  assert.equal(config.noiseFloorRms, 180 / 32767)
})

test('voice.gate.web — 빠졌거나 잘못된 필드만 폴백으로 채운다', () => {
  assert.deepEqual(parseVoiceGateConfig(undefined, fallback), fallback)
  assert.deepEqual(parseVoiceGateConfig('not json', fallback), fallback)
  assert.deepEqual(parseVoiceGateConfig('[1,2]', fallback), fallback)
  const partial = parseVoiceGateConfig('{"silence_close_ms":900,"min_speech_ms":"200","open_level":-1}', fallback)
  assert.deepEqual(partial, { ...fallback, silenceToCloseMs: 900 })
})

const categoriesJson = JSON.stringify([
  { id: 'aegyo', title: { ko: '애교', en: 'Cute' }, description: { ko: '가볍고 귀여운 반응을 볼 수 있어요.', en: 'Light, cute reactions.' } },
  { id: 'touch', title: { ko: '장난' }, description: { ko: '장난스럽게 다가오는 반응이에요.' } },
  { id: 'TOUCH', title: { ko: '중복' } },
  { id: '', title: { ko: 'id 없음' } },
  { id: 'nameless' },
  { id: 'private', title: { ko: '스페셜', ja: 'スペシャル' } },
])

test('action.categories — 현재 언어, 없으면 ko 로 풀고 순서를 지킨다', () => {
  assert.deepEqual(parseActionCategories(categoriesJson, 'en-US'), [
    { id: 'aegyo', title: 'Cute', description: 'Light, cute reactions.' },
    { id: 'touch', title: '장난', description: '장난스럽게 다가오는 반응이에요.' },
    { id: 'private', title: '스페셜', description: '' },
  ])
  assert.equal(parseActionCategories(categoriesJson, 'ja-JP')[2].title, 'スペシャル')
})

test('action.categories — 없거나 깨졌거나 비면 null(내장 목록)', () => {
  assert.equal(parseActionCategories(undefined, 'ko-KR'), null)
  assert.equal(parseActionCategories('{', 'ko-KR'), null)
  assert.equal(parseActionCategories('{"id":"aegyo"}', 'ko-KR'), null)
  assert.equal(parseActionCategories('[]', 'ko-KR'), null)
})

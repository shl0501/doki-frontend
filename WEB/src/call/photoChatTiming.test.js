import assert from 'node:assert/strict'
import test from 'node:test'
import { PHOTO_CHAT_TIMING, photoChatTiming } from './photoChatTiming.ts'

test('photo_chat 기본 속도: 글자 2배(17·21·22), 프롤로그는 한 번에 비운다 (2026-10-18)', () => {
  assert.equal(PHOTO_CHAT_TIMING.char_ms, 17)
  assert.equal(PHOTO_CHAT_TIMING.sub_char_ms, 21)
  assert.equal(PHOTO_CHAT_TIMING.ending_char_ms, 22)
  assert.equal(PHOTO_CHAT_TIMING.erase_char_ms, 0)
  assert.deepEqual(photoChatTiming(null), PHOTO_CHAT_TIMING)
})

test('서버 timing 이 새 키(erase_char_ms·ending_char_ms)까지 덮고, 모르는 키·잘못된 값은 버린다', () => {
  const t = photoChatTiming({ erase_char_ms: 14, ending_char_ms: 60, char_ms: 45, future_key: 5, sub_char_ms: -1, typing_ms: Number.NaN })
  assert.equal(t.erase_char_ms, 14)
  assert.equal(t.ending_char_ms, 60)
  assert.equal(t.char_ms, 45)
  assert.equal(t.sub_char_ms, 21)
  assert.equal(t.typing_ms, 600)
  assert.equal('future_key' in t, false)
})

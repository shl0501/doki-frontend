import assert from 'node:assert/strict'
import test from 'node:test'
import { isFinalTurnRefusal, isFreeUnlock, webLimitOf } from './webDailyLimit.ts'

class ApiError extends Error {
  constructor(message, status, code = null, payload = {}) {
    super(message)
    this.status = status
    this.code = code
    this.payload = payload
  }
}

test('무료 열기 하루 한도는 무엇을 몇 번 열었는지까지 읽는다', () => {
  assert.deepEqual(
    webLimitOf(new ApiError('x', 429, 'DAILY_FREE_UNLOCK_LIMIT_REACHED', { kind: 'photo', limit: 10, used: 10 })),
    { kind: 'freeUnlock', target: 'photo', limit: 10, used: 10 },
  )
  assert.deepEqual(
    webLimitOf(new ApiError('x', 429, 'DAILY_FREE_UNLOCK_LIMIT_REACHED', { kind: 'special_clip' })),
    { kind: 'freeUnlock', target: 'special_clip', limit: null, used: null },
  )
  assert.deepEqual(
    webLimitOf(new ApiError('x', 429, 'DAILY_FREE_UNLOCK_LIMIT_REACHED', { kind: 'video', limit: '3' })),
    { kind: 'freeUnlock', target: null, limit: null, used: null },
    '모르는 종류·숫자가 아닌 값은 버린다',
  )
})

test('대화 하루 한도와 텍스트 채팅 막힘을 구분한다', () => {
  assert.deepEqual(
    webLimitOf(new ApiError('x', 429, 'DAILY_REPLY_LIMIT_REACHED', { limit: 50, used: 50 })),
    { kind: 'reply', limit: 50, used: 50 },
  )
  assert.deepEqual(webLimitOf(new ApiError('x', 403, 'TEXT_CHAT_DISABLED')), { kind: 'textChatDisabled' })
  // StreamError 처럼 payload 가 없어도 코드만으로 읽는다.
  assert.deepEqual(webLimitOf({ status: 429, code: 'DAILY_REPLY_LIMIT_REACHED' }), { kind: 'reply', limit: null, used: null })
})

test('다른 실패는 한도로 읽지 않는다', () => {
  assert.equal(webLimitOf(new ApiError('x', 429, 'GENERATION_CAPACITY_EXCEEDED')), null)
  assert.equal(webLimitOf(new ApiError('x', 402, 'INSUFFICIENT_CREDIT')), null)
  assert.equal(webLimitOf(new ApiError('x', 500)), null)
  assert.equal(webLimitOf(new Error('x')), null)
  assert.equal(webLimitOf(null), null)
})

test('한도·막힘만 재시도와 폴백을 건너뛴다', () => {
  assert.equal(isFinalTurnRefusal('DAILY_REPLY_LIMIT_REACHED'), true)
  assert.equal(isFinalTurnRefusal('TEXT_CHAT_DISABLED'), true)
  // 크레딧 소진은 충전 전까지 같은 402 다 — 재시도·폴백하지 않는다.
  assert.equal(isFinalTurnRefusal('INSUFFICIENT_CREDIT'), true)
  assert.equal(isFinalTurnRefusal('GENERATION_CAPACITY_EXCEEDED'), false)
  assert.equal(isFinalTurnRefusal('CHAT_STREAM_NOT_AVAILABLE'), false)
  assert.equal(isFinalTurnRefusal(null), false)
})

test('가격 0 만 무료다', () => {
  assert.equal(isFreeUnlock(0), true)
  assert.equal(isFreeUnlock(30), false)
  assert.equal(isFreeUnlock(null), false)
  assert.equal(isFreeUnlock(undefined), false)
})

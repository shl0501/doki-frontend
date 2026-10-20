import assert from 'node:assert/strict'
import test from 'node:test'
import {
  BILLING_TICK_LEAD_MS,
  BILLING_TICK_RETRY_MS,
  creditShortageOf,
  isMeteredBilling,
  nextTickDelay,
  parseCallBilling,
} from './callCredit.ts'

class ApiError extends Error {
  constructor(message, status, code = null, payload = {}) {
    super(message)
    this.status = status
    this.code = code
    this.payload = payload
  }
}

test('402 INSUFFICIENT_CREDIT 는 필요·보유 크레딧까지 읽는다', () => {
  assert.deepEqual(
    creditShortageOf(new ApiError('x', 402, 'INSUFFICIENT_CREDIT', { required: 30, available: 12 })),
    { required: 30, available: 12 },
  )
  // 스트림 오류처럼 payload 가 없어도 코드만으로 소진이다.
  assert.deepEqual(creditShortageOf({ status: 402, code: 'INSUFFICIENT_CREDIT' }), { required: null, available: null })
  assert.deepEqual(
    creditShortageOf(new ApiError('x', 402, 'INSUFFICIENT_CREDIT', { required: '30' })),
    { required: null, available: null },
    '숫자가 아닌 값은 버린다',
  )
})

test('다른 실패는 크레딧 부족으로 읽지 않는다', () => {
  assert.equal(creditShortageOf(new ApiError('x', 403, 'GUEST_CALL_LIMIT_REACHED')), null)
  assert.equal(creditShortageOf(new ApiError('x', 429, 'DAILY_REPLY_LIMIT_REACHED')), null)
  assert.equal(creditShortageOf(new ApiError('x', 402)), null)
  assert.equal(creditShortageOf(new Error('x')), null)
  assert.equal(creditShortageOf(null), null)
})

test('통화 시작 billing·tick 응답을 읽는다', () => {
  assert.deepEqual(
    parseCallBilling({ per_minute: 30, billed_until: '2026-10-21T10:01:00Z', billed_minutes: 1 }),
    { perMinute: 30, billedUntil: Date.parse('2026-10-21T10:01:00Z'), billedMinutes: 1, creditBalance: null },
  )
  assert.deepEqual(
    parseCallBilling({ per_minute: 30, billed_until: '2026-10-21T10:02:00+00:00', billed_minutes: 2, credit_balance: 140 }),
    { perMinute: 30, billedUntil: Date.parse('2026-10-21T10:02:00Z'), billedMinutes: 2, creditBalance: 140 },
  )
  // 여자친구 통화가 아니거나 가격 0 — tick 은 per_minute 0, billed_until null 로 온다.
  assert.deepEqual(
    parseCallBilling({ per_minute: 0, billed_until: null, billed_minutes: 0, credit_balance: 50 }),
    { perMinute: 0, billedUntil: null, billedMinutes: 0, creditBalance: 50 },
  )
  assert.equal(parseCallBilling(null), null, '여자친구 통화가 아니면 billing 은 null')
  assert.equal(parseCallBilling(undefined), null, '옛 서버는 필드가 없다')
  assert.equal(parseCallBilling([]), null)
  assert.equal(parseCallBilling({ per_minute: 30, billed_until: 'not-a-date' }).billedUntil, null)
  assert.equal(parseCallBilling({ per_minute: -5, billed_until: null }).perMinute, 0)
})

test('과금은 가격과 이용권 끝이 모두 있을 때만 예약한다', () => {
  const until = Date.parse('2026-10-21T10:01:00Z')
  assert.equal(isMeteredBilling({ perMinute: 30, billedUntil: until, billedMinutes: 1, creditBalance: null }), true)
  assert.equal(isMeteredBilling({ perMinute: 0, billedUntil: until, billedMinutes: 1, creditBalance: null }), false)
  assert.equal(isMeteredBilling({ perMinute: 30, billedUntil: null, billedMinutes: 0, creditBalance: null }), false)
  assert.equal(isMeteredBilling(null), false)
})

test('다음 tick 은 이용권 끝 5초 전, 이미 지났으면 바로', () => {
  const until = Date.parse('2026-10-21T10:01:00Z')
  const billing = { perMinute: 30, billedUntil: until, billedMinutes: 1, creditBalance: null }
  assert.equal(BILLING_TICK_LEAD_MS, 5000)
  assert.equal(BILLING_TICK_RETRY_MS, 15000)
  assert.equal(nextTickDelay(billing, until - 60_000), 55_000)
  assert.equal(nextTickDelay(billing, until - 5_000), 0)
  assert.equal(nextTickDelay(billing, until - 2_000), 0, 'lead 안쪽이면 바로')
  assert.equal(nextTickDelay(billing, until + 30_000), 0, '지났으면 바로')
  assert.equal(nextTickDelay(billing, until - 60_000, 10_000), 50_000)
  assert.equal(nextTickDelay({ ...billing, perMinute: 0 }, until - 60_000), null, '과금 없는 통화는 예약하지 않는다')
  assert.equal(nextTickDelay(null, 0), null)
})

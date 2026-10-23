import assert from 'node:assert/strict'
import test from 'node:test'
import { feedbackBody, parseFeedbackClaim, parseFeedbackStatus } from './feedback.ts'

test('켜져 있고 아직 안 냈을 때만 묻는다', () => {
  assert.deepEqual(parseFeedbackStatus({ enabled: true, reward: 30, submitted: false }), { reward: 30, shouldAsk: true })
  assert.equal(parseFeedbackStatus({ enabled: true, reward: 30, submitted: true }).shouldAsk, false)
  assert.equal(parseFeedbackStatus({ enabled: false, reward: 30, submitted: false }).shouldAsk, false)
  assert.equal(parseFeedbackStatus({ detail: 'x' }), null)
  assert.equal(parseFeedbackStatus(null), null)
})

test('보상 응답을 읽는다', () => {
  assert.deepEqual(parseFeedbackClaim({ granted: 30, already: false, credit_balance: 130 }), { granted: 30, already: false })
  assert.deepEqual(parseFeedbackClaim({ granted: 0, already: true }), { granted: 0, already: true })
  assert.equal(parseFeedbackClaim({}), null)
})

test('별점은 1~5, 빈 의견은 null', () => {
  assert.deepEqual(feedbackBody(9, '   ', 'es-ES'), { rating: 5, comment: null, platform: 'web', locale: 'es-ES' })
  assert.equal(feedbackBody(0, ' 좋아요 ', 'ko-KR').rating, 1)
  assert.equal(feedbackBody(4, ' 좋아요 ', 'ko-KR').comment, '좋아요')
})

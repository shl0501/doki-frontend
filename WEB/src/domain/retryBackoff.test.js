import assert from 'node:assert/strict'
import test from 'node:test'
import { TERMS_RETRY_ATTEMPTS, termsRetryDelayMs, voiceReconnectDelayMs } from './retryBackoff.ts'

test('voiceReconnectDelayMs 는 1·2·4초로 벌어지고 8초에서 멈춘다', () => {
  assert.deepEqual(
    [1, 2, 3, 4, 5, 6].map(voiceReconnectDelayMs),
    [1000, 2000, 4000, 8000, 8000, 8000],
  )
})

test('voiceReconnectDelayMs 는 0 이하를 첫 시도로 본다', () => {
  assert.equal(voiceReconnectDelayMs(0), 1000)
  assert.equal(voiceReconnectDelayMs(-3), 1000)
})

test('termsRetryDelayMs 는 세 번 시도하며 1·2·4초 간격', () => {
  assert.equal(TERMS_RETRY_ATTEMPTS, 3)
  assert.deepEqual([0, 1, 2].map(termsRetryDelayMs), [1000, 2000, 4000])
})

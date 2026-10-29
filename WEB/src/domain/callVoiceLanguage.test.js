import assert from 'node:assert/strict'
import test from 'node:test'
import { callLanguageBlockOf, callLanguageTarget, voiceLanguageUnavailableOf } from './callVoiceLanguage.ts'

class ApiError extends Error {
  constructor(message, status, code = null, payload = {}) {
    super(message)
    this.status = status
    this.code = code
    this.payload = payload
  }
}

test('409 VOICE_LANGUAGE_NOT_AVAILABLE 는 언어와 가능한 언어를 읽는다', () => {
  assert.deepEqual(
    voiceLanguageUnavailableOf(new ApiError('x', 409, 'VOICE_LANGUAGE_NOT_AVAILABLE', { locale: 'hi', available: ['ko'] })),
    { locale: 'hi', available: ['ko'] },
  )
  assert.deepEqual(
    voiceLanguageUnavailableOf(new ApiError('x', 409, 'VOICE_LANGUAGE_NOT_AVAILABLE', { available: ['ko', '', 3, ' ja '] })),
    { locale: '', available: ['ko', 'ja'] },
    '빈 값·문자열 아닌 값은 버린다',
  )
  assert.deepEqual(
    voiceLanguageUnavailableOf(new ApiError('x', 409, 'VOICE_LANGUAGE_NOT_AVAILABLE')),
    { locale: '', available: [] },
  )
})

test('다른 실패는 언어 문제로 읽지 않는다', () => {
  assert.equal(voiceLanguageUnavailableOf(new ApiError('x', 409, 'CALL_RUN_CLOSED')), null)
  assert.equal(voiceLanguageUnavailableOf(new ApiError('x', 402, 'INSUFFICIENT_CREDIT')), null)
  assert.equal(voiceLanguageUnavailableOf(new ApiError('x', 500, 'VOICE_LANGUAGE_NOT_AVAILABLE')), null, '409 가 아니면 아니다')
  assert.equal(voiceLanguageUnavailableOf(new Error('x')), null)
  assert.equal(voiceLanguageUnavailableOf(null), null)
})

test('바꿔 걸 언어는 한국어가 먼저, 없으면 아는 첫 언어', () => {
  assert.deepEqual(callLanguageTarget(['ja', 'ko']), { appLocale: 'ko-KR', name: '한국어' })
  assert.deepEqual(callLanguageTarget(['xx', 'ja']), { appLocale: 'ja-JP', name: '日本語' })
  assert.deepEqual(callLanguageTarget(['es']), { appLocale: 'es-ES', name: 'Español' })
  assert.equal(callLanguageTarget(['xx']), null)
  assert.equal(callLanguageTarget([]), null)
})

test('프로필의 통화 언어에 지금 언어가 없으면 연결 전에 막는다', () => {
  assert.deepEqual(callLanguageBlockOf(['ko', 'ja'], 'es-ES'), { locale: 'es', available: ['ko', 'ja'] })
  assert.equal(callLanguageBlockOf(['ko', 'es'], 'es-ES'), null)
  assert.deepEqual(callLanguageBlockOf([], 'ko-KR'), { locale: 'ko', available: [] }, '빈 목록은 어느 언어로도 못 건다')
  assert.equal(callLanguageBlockOf(null, 'es-ES'), null, '목록이 없으면 막지 않는다(구버전 서버)')
  assert.equal(callLanguageBlockOf(undefined, 'es-ES'), null)
})

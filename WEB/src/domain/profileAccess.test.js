import { test } from 'node:test'
import assert from 'node:assert/strict'
import { classifyProfileFailure } from './profileAccess.ts'

test('404는 찾을 수 없는 캐릭터다', () => {
  assert.equal(classifyProfileFailure(404, null), 'notFound')
})

test('성인·본인인증 403은 코드로 가른다', () => {
  assert.equal(classifyProfileFailure(403, 'IDENTITY_VERIFICATION_REQUIRED'), 'identityRequired')
  assert.equal(classifyProfileFailure(403, 'ADULT_REQUIRED'), 'adultRequired')
})

test('해외 접속 403은 자기 신고·지역 차단으로 가른다', () => {
  assert.equal(classifyProfileFailure(403, 'ADULT_SELF_DECLARATION_REQUIRED'), 'selfDeclareRequired')
  assert.equal(classifyProfileFailure(403, 'REGION_RESTRICTED'), 'regionBlocked')
})

test('코드를 모르는 403은 이용할 수 없음이다', () => {
  assert.equal(classifyProfileFailure(403, null), 'unavailable')
  assert.equal(classifyProfileFailure(403, 'SOMETHING_ELSE'), 'unavailable')
})

test('나머지는 재시도할 수 있는 오류다', () => {
  assert.equal(classifyProfileFailure(500, null), 'error')
  assert.equal(classifyProfileFailure(401, 'ADULT_REQUIRED'), 'error')
})

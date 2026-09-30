import assert from 'node:assert/strict'
import test from 'node:test'

import { maskPhone, normalizePhone } from './phone.ts'

test('휴대폰 번호를 서버와 같은 규칙으로 읽는다', () => {
  assert.equal(normalizePhone('010-1234-5678'), '01012345678')
  assert.equal(normalizePhone('+82 10-1234-5678'), '01012345678')
  assert.equal(normalizePhone('011 123 4567'), '0111234567')
  assert.equal(normalizePhone('02-123-4567'), null)
  assert.equal(normalizePhone('mail@example.com'), null)
})

test('가운데를 가린다', () => {
  assert.equal(maskPhone('01012345678'), '010-****-5678')
  assert.equal(maskPhone('0111234567'), '011-****-4567')
})

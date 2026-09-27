import assert from 'node:assert/strict'
import test from 'node:test'

import { parseCharacterId } from './routeParams.ts'

test('캐릭터 id는 양의 정수 문자열만 받는다', () => {
  assert.equal(parseCharacterId('2'), 2)
  assert.equal(parseCharacterId('120'), 120)
  for (const bad of ['2abc', 'abc', '0', '-1', '', ' 3', '3 ', '1.5', '9007199254740993', undefined]) {
    assert.equal(parseCharacterId(bad), null, String(bad))
  }
})

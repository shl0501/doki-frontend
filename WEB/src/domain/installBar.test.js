import assert from 'node:assert/strict'
import test from 'node:test'

import { INSTALL_BAR_SNOOZE_MS, isSnoozed, parseDismissedAt } from './installBar.ts'

const NOW = 1_800_000_000_000

test('닫은 적이 없으면 띄운다', () => {
  assert.equal(isSnoozed(null, NOW), false)
})

test('닫은 뒤 한동안은 다시 띄우지 않는다', () => {
  assert.equal(isSnoozed(NOW - 1000, NOW), true)
  assert.equal(isSnoozed(NOW - INSTALL_BAR_SNOOZE_MS + 1, NOW), true)
})

test('쉬는 기간이 지나면 한 번 더 권한다', () => {
  assert.equal(isSnoozed(NOW - INSTALL_BAR_SNOOZE_MS, NOW), false)
})

test('망가진 저장값은 닫은 적 없는 것으로 본다', () => {
  assert.equal(parseDismissedAt('abc'), null)
  assert.equal(parseDismissedAt(''), null)
  assert.equal(parseDismissedAt('-5'), null)
  assert.equal(parseDismissedAt(String(NOW)), NOW)
})

import assert from 'node:assert/strict'
import test from 'node:test'
import { sortConversationHistory } from './conversationHistory.ts'

const row = (id, created_at) => ({ id, created_at })

test('오래된 순으로 온 응답은 그대로 오래된 순', () => {
  const rows = [row(1, '2026-09-04T22:42:00Z'), row(2, '2026-09-04T22:52:00Z'), row(3, '2026-09-04T23:02:00Z')]
  assert.deepEqual(sortConversationHistory(rows).map((r) => r.id), [1, 2, 3])
})

test('최신순으로 온 응답도 오래된 순으로 뒤집힌다', () => {
  const rows = [row(3, '2026-09-04T23:02:00Z'), row(2, '2026-09-04T22:52:00Z'), row(1, '2026-09-04T22:42:00Z')]
  assert.deepEqual(sortConversationHistory(rows).map((r) => r.id), [1, 2, 3])
})

test('같은 시각이면 id 오름차순', () => {
  const rows = [row(7, '2026-09-04T22:42:00Z'), row(5, '2026-09-04T22:42:00Z'), row(6, '2026-09-04T22:42:00Z')]
  assert.deepEqual(sortConversationHistory(rows).map((r) => r.id), [5, 6, 7])
})

test('시각이 하나라도 비면 받은 순서를 지킨다', () => {
  const rows = [row(3, '2026-09-04T23:02:00Z'), row(2, null), row(1, '2026-09-04T22:42:00Z')]
  assert.deepEqual(sortConversationHistory(rows).map((r) => r.id), [3, 2, 1])
})

test('입력 배열은 건드리지 않는다', () => {
  const rows = [row(2, '2026-09-04T22:52:00Z'), row(1, '2026-09-04T22:42:00Z')]
  sortConversationHistory(rows)
  assert.deepEqual(rows.map((r) => r.id), [2, 1])
})

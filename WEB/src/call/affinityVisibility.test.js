import assert from 'node:assert/strict'
import test from 'node:test'
import { isAffinityHidden, visibleAffinity } from './affinityVisibility.ts'

const assessment = (turnNo, score = 42) => ({
  score, target: 50, rulesVersion: 'affinity-rules-v1',
  lastTurn: { turnNo, turnTotal: 7, topCategory: 'CARE' },
})

test('first six replies expose the actual assessment without altering scoring', () => {
  const value = assessment(6)
  assert.equal(visibleAffinity(value, 6), value)
  assert.equal(isAffinityHidden(0), false)
})

test('seventh reply hides every score field even while its assessment is pending', () => {
  assert.equal(visibleAffinity(assessment(6), 7), null)
  assert.equal(visibleAffinity(assessment(7), 7), null)
  assert.equal(visibleAffinity(assessment(10, 100), 10), null)
  assert.equal(isAffinityHidden(7), true)
})

test('restored assessment cannot expose a score while transcript reloads', () => {
  assert.equal(visibleAffinity(assessment(8), 0), null)
  assert.equal(isAffinityHidden(0, 8), true)
})

test('new stage and failed seventh submission can show the last valid score again', () => {
  assert.equal(isAffinityHidden(0, 0), false)
  assert.equal(isAffinityHidden(6, 6), false)
  assert.equal(visibleAffinity(null, 0), null)
})

import assert from 'node:assert/strict'
import test from 'node:test'

import { allCallStages } from './callStage.ts'

const states = (reachedStage) =>
  allCallStages(reachedStage).map(({ isCleared, isPlayable, isUnlocked }) => ({
    isCleared,
    isPlayable,
    isUnlocked,
  }))

test('첫 통화 전에는 1단계만 도전할 수 있다', () => {
  assert.deepEqual(states(null), [
    { isCleared: false, isPlayable: true, isUnlocked: true },
    { isCleared: false, isPlayable: false, isUnlocked: false },
    { isCleared: false, isPlayable: false, isUnlocked: false },
  ])
})

test('통과한 단계 다음 한 단계만 새로 열린다', () => {
  assert.deepEqual(states(1), [
    { isCleared: true, isPlayable: false, isUnlocked: true },
    { isCleared: false, isPlayable: true, isUnlocked: true },
    { isCleared: false, isPlayable: false, isUnlocked: false },
  ])
  assert.deepEqual(states(2), [
    { isCleared: true, isPlayable: false, isUnlocked: true },
    { isCleared: true, isPlayable: false, isUnlocked: true },
    { isCleared: false, isPlayable: true, isUnlocked: true },
  ])
})

test('마지막 단계를 통과하면 모든 단계가 통과 상태다', () => {
  assert.deepEqual(states(3), [
    { isCleared: true, isPlayable: false, isUnlocked: true },
    { isCleared: true, isPlayable: false, isUnlocked: true },
    { isCleared: true, isPlayable: false, isUnlocked: true },
  ])
})
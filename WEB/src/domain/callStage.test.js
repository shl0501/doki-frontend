import assert from 'node:assert/strict'
import test from 'node:test'

import { previousStageName, startStage } from './callStage.ts'

const stage = (index, isUnlocked, isCleared, extra = {}) => ({
  index,
  name: `S${index}`,
  isUnlocked,
  isCleared,
  isPlayable: isUnlocked && !isCleared,
  ...extra,
})

test('startStage 는 지금 도전할 수 있는 자리, 없으면 마지막 열린 자리, 없으면 첫 카드', () => {
  assert.equal(startStage([stage(1, true, true), stage(2, true, false), stage(3, false, false)])?.index, 2)
  assert.equal(startStage([stage(1, true, true), stage(2, true, true), stage(3, true, true)])?.index, 3)
  assert.equal(startStage([stage(1, false, false), stage(2, false, false)])?.index, 1)
  assert.equal(startStage([]), null)
})

test('previousStageName 은 서버 카탈로그 값을 우선하고, 없으면 로컬 이름표로 떨어진다', () => {
  assert.equal(previousStageName(stage(2, false, false, { previousName: '알아가는 중' })), '알아가는 중')
  assert.equal(previousStageName(stage(4, true, false, { previousName: '여자친구' })), '여자친구')
  assert.equal(previousStageName(stage(1, true, false)), null)
  assert.equal(previousStageName(stage(3, false, false)), '썸타는 중')
})

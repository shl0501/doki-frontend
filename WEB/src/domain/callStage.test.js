import assert from 'node:assert/strict'
import test from 'node:test'

import { fallbackStageName, previousStageName, stageShortLabel, startStage } from './callStage.ts'
import { translate } from '../i18n/locale.ts'

const ko = (key, params) => translate('ko-KR', key, params)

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
  assert.equal(previousStageName(stage(2, false, false, { previousName: '처음 만남' }), ko), '처음 만남')
  assert.equal(previousStageName(stage(4, true, false, { previousName: '여자친구' }), ko), '여자친구')
  assert.equal(previousStageName(stage(1, true, false), ko), null)
  assert.equal(previousStageName(stage(3, false, false), ko), '썸타는 중')
  // 서버 이름은 번역하지 않는다 — 폴백만 화면 언어로.
  const en = (key, params) => translate('en-US', key, params)
  assert.equal(previousStageName(stage(2, false, false, { previousName: '처음 만남' }), en), '처음 만남')
  assert.equal(previousStageName(stage(3, false, false), en), 'Growing closer')
})

test('서버 이름이 없을 때의 폴백 — 관계 단계는 이름표, 보너스는 "스테이지 N"', () => {
  assert.equal(fallbackStageName(1, ko), '알아가는 중')
  assert.equal(fallbackStageName(3, ko), '여자친구')
  assert.equal(fallbackStageName(5, ko), '스테이지 5')
  assert.equal(stageShortLabel(null), 'stage.beforeFirstChat')
  assert.equal(stageShortLabel(null, true), 'stage.inProgress')
  assert.equal(stageShortLabel(9), 'stage.name.girlfriend')
})

import assert from 'node:assert/strict'
import test from 'node:test'

import { guestTurnLimit, stageIndex, turnLimit } from './callMission.ts'
import { translate } from '../i18n/locale.ts'

// iOS CallStageTests 미러 (CallMission 부분)

test('배지는 완료한 관계 단계보다 활성 통화 단계를 우선한다', () => {
  assert.equal(stageIndex({ index: 2 }, 1), 2)
})

test('활성 단계가 없으면 완료한 관계 단계를 쓴다', () => {
  assert.equal(stageIndex(null, 2), 2)
})

test('둘 다 없으면 1단계다', () => {
  assert.equal(stageIndex(null, null), 1)
})

test('서버 보너스 단계는 1..3 으로 clamp 하지 않고 그대로 보여 준다', () => {
  assert.equal(translate('ko-KR', 'stage.badge', { n: stageIndex({ index: 4 }, 3) }), '스테이지 4')
})

test('게임 규칙은 원격 설정을 읽고 없으면 내장 폴백이다', () => {
  assert.equal(turnLimit(), 10)
  assert.equal(guestTurnLimit(), 3)
  assert.equal(turnLimit((key, fallback) => (key === 'game.call_turn_limit' ? 12 : fallback)), 12)
  assert.equal(turnLimit(() => 0), 1)
})

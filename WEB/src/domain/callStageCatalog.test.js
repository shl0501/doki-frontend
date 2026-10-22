import assert from 'node:assert/strict'
import test from 'node:test'

import {
  buildCallStageCatalog,
  CallStageCatalogValidationError,
  connectingPhotoUrl,
  relationshipStageLabels,
} from './callStageCatalog.ts'
import { stageDisplayName } from './callStage.ts'
import { translate } from '../i18n/locale.ts'

const ko = (key, params) => translate('ko-KR', key, params)
/** 화면이 그리는 이름표 — 서버 라벨은 그대로, 빈 칸은 한국어 폴백. */
const ladder = (options) => relationshipStageLabels(options).map((step) => ({ index: step.index, label: stageDisplayName(step, ko) }))

// iOS CallStageTests 미러 (서버 카탈로그 부분)

const option = (index, label, kind, unlocked) => ({ index, label, kind, unlocked })
const detail = (stage, stages) => ({ stage, stages })

test('카탈로그는 관계 캐시가 아니라 서버 unlock 플래그를 복사한다', () => {
  const catalog = buildCallStageCatalog(
    detail(0, [option(1, '알아가는 중', 'relationship', true), option(2, '썸타는 중', 'relationship', false)]),
  )
  assert.deepEqual(
    catalog.stages.map((s) => s.isUnlocked),
    [true, false],
  )
  assert.deepEqual(
    catalog.stages.map((s) => s.isCleared),
    [false, false],
  )
})

test('클리어한 단계 다음의 서버 unlocked 단계가 firstPlayable 이다', () => {
  const catalog = buildCallStageCatalog(
    detail(1, [
      option(1, '알아가는 중', 'relationship', true),
      option(2, '썸타는 중', 'relationship', true),
      option(3, '여자친구', 'relationship', false),
    ]),
  )
  assert.equal(catalog.stage(1).isCleared, true)
  assert.equal(catalog.firstPlayable?.index, 2)
  assert.equal(catalog.stage(2).previousName, '알아가는 중')
})

test('정렬되지 않은 서버 단계를 정렬한 뒤 previousName 을 잇는다', () => {
  const catalog = buildCallStageCatalog(
    detail(0, [
      option(3, '여자친구', 'relationship', false),
      option(1, '알아가는 중', 'relationship', true),
      option(2, '썸타는 중', 'relationship', false),
    ]),
  )
  assert.deepEqual(
    catalog.stages.map((s) => s.index),
    [1, 2, 3],
  )
  assert.deepEqual(
    catalog.stages.map((s) => s.previousName),
    [null, '알아가는 중', '썸타는 중'],
  )
})

test('열린 보너스는 playable 이지만 cleared 로 표시되지 않는다', () => {
  const bonus = buildCallStageCatalog(
    detail(3, [
      option(1, '알아가는 중', 'relationship', true),
      option(2, '썸타는 중', 'relationship', true),
      option(3, '여자친구', 'relationship', true),
      option(4, '특전', 'bonus', true),
    ]),
  ).stage(4)
  assert.equal(bonus.previousName, '여자친구')
  assert.equal(bonus.isCleared, false)
  assert.equal(bonus.isPlayable, true)
  assert.equal(bonus.isBonus, true)
})

test('빈 목록과 중복 index 는 거부한다', () => {
  assert.throws(
    () => buildCallStageCatalog(detail(0, [])),
    (error) => error instanceof CallStageCatalogValidationError && error.reason.kind === 'emptyStages',
  )
  assert.throws(
    () =>
      buildCallStageCatalog(
        detail(0, [option(1, '첫 번째', 'relationship', true), option(1, '중복', 'relationship', true)]),
      ),
    (error) =>
      error instanceof CallStageCatalogValidationError &&
      error.reason.kind === 'duplicateIndex' &&
      error.reason.index === 1,
  )
})

test('nextPlayable 은 서버가 잠근 단계를 절대 돌려주지 않는다', () => {
  const catalog = buildCallStageCatalog(
    detail(1, [
      option(1, '알아가는 중', 'relationship', true),
      option(2, '썸타는 중', 'relationship', false),
      option(3, '여자친구', 'relationship', true),
    ]),
  )
  assert.equal(catalog.nextPlayable(1)?.index, 3)
  assert.equal(catalog.stage(2).isPlayable, false)
})

test('프로필 사다리는 서버 relationship 라벨을 쓰고, 없으면 로컬 이름표로 돈다', () => {
  assert.deepEqual(
    ladder([
      option(2, '두근두근', 'relationship', false),
      option(4, '보너스', 'bonus', true),
      option(1, '처음 만남', 'relationship', true),
      option(3, null, 'relationship', false),
    ]),
    [
      { index: 1, label: '처음 만남' },
      { index: 2, label: '두근두근' },
      { index: 3, label: '여자친구' },
    ],
  )
  assert.deepEqual(ladder(undefined), [
    { index: 1, label: '알아가는 중' },
    { index: 2, label: '썸타는 중' },
    { index: 3, label: '여자친구' },
  ])
  // 서버 이름은 번역하지 않고, 빈 칸만 폴백이 채운다.
  assert.deepEqual(relationshipStageLabels([option(1, null, 'relationship', true)]), [{ index: 1, name: '' }])
})

test('connectingPhotoUrl 은 고른 단계 사진을 쓰고, 없을 때만 프로필 사진으로 떨어진다', () => {
  const profile = {
    profile_photo_url: 'profile.jpg',
    stages: [
      { index: 1, label: 'one', photo_url: 's1.jpg' },
      { index: 2, label: 'two', photo_url: 's2.jpg' },
      { index: 3, label: 'three', photo_url: null },
      { index: 4, label: 'four', photo_url: '' },
    ],
  }
  assert.equal(connectingPhotoUrl(profile, 2), 's2.jpg')
  assert.equal(connectingPhotoUrl(profile, 1), 's1.jpg')
  assert.equal(connectingPhotoUrl(profile, 3), 'profile.jpg')
  assert.equal(connectingPhotoUrl(profile, 4), 'profile.jpg')
  assert.equal(connectingPhotoUrl(profile, 9), 'profile.jpg')
  assert.equal(connectingPhotoUrl({ profile_photo_url: null }, 2), null)
})

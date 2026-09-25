import assert from 'node:assert/strict'
import test from 'node:test'

import { callActionCategory, callActionClipKey } from './callActionCategory.ts'

const action = (extra = {}) => ({
  url: '',
  category: null,
  action_category: null,
  clip_key: null,
  ...extra,
})

test('서버가 지정한 네 구역과 별칭을 최우선으로 사용한다', () => {
  assert.equal(callActionCategory(action({ category: 'cute', clip_key: 'hair_flip' })), 'aegyo')
  assert.equal(callActionCategory(action({ category: 'interactive' })), 'touch')
  assert.equal(callActionCategory(action({ category: 'seductive' })), 'allure')
  assert.equal(callActionCategory(action({ category: 'mature' })), 'private')
  assert.equal(
    callActionCategory(action({ category: 'cute', action_category: 'sexy' })),
    'allure',
  )
})

test('구버전 응답은 단계 접두사가 붙은 URL에서도 원래 행동 키로 분류한다', () => {
  const urlAction = action({ url: 'https://cdn.example/api-svc/characters/6/calls/s3__hair_flip/original.mp4' })
  assert.equal(callActionClipKey(urlAction), 'hair_flip')
  assert.equal(callActionCategory(urlAction), 'allure')
})

test('알 수 없는 행동은 수위를 추측하지 않고 애교에 둔다', () => {
  assert.equal(callActionCategory(action({ clip_key: 'brand_new_pose' })), 'aegyo')
})

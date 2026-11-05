import assert from 'node:assert/strict'
import test from 'node:test'

import {
  backFallbackPath,
  hasInAppHistory,
  locationPath,
  loginReturnPath,
} from './navigation.ts'

test('로그인 복귀 주소는 query와 hash까지 보존한다', () => {
  assert.equal(
    locationPath({ pathname: '/shorts/player', search: '?start=17', hash: '#comments' }),
    '/shorts/player?start=17#comments',
  )
})

test('로그인 복귀 주소는 앱 내부 경로만 허용한다', () => {
  assert.equal(loginReturnPath('/characters/3?tab=all'), '/characters/3?tab=all')
  assert.equal(loginReturnPath('https://example.com'), null)
  assert.equal(loginReturnPath('//example.com/path'), null)
  assert.equal(loginReturnPath('/login?again=1'), null)
})

test('상세 화면은 직접 링크일 때 돌아갈 부모 화면이 있다', () => {
  assert.equal(backFallbackPath('/characters/3'), '/explore')
  assert.equal(backFallbackPath('/chat/3'), '/chat')
  assert.equal(backFallbackPath('/call/3/stage'), '/characters/3')
  assert.equal(backFallbackPath('/shorts/player'), '/shorts')
  assert.equal(backFallbackPath('/my/settings'), '/my')
  assert.equal(backFallbackPath('/my/credits/free'), '/my')
})

test('React Router 히스토리 인덱스가 양수일 때만 앱 내 뒤로가기를 허용한다', () => {
  assert.equal(hasInAppHistory({ idx: 2 }), true)
  assert.equal(hasInAppHistory({ idx: 0 }), false)
  assert.equal(hasInAppHistory(null), false)
})

import assert from 'node:assert/strict'
import test from 'node:test'

import { installPath, isIos } from './appInstall.ts'

const IPHONE =
  'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1'
const ANDROID =
  'Mozilla/5.0 (Linux; Android 14; SM-S921N) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36'
const MAC =
  'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15'
const KAKAO = `${ANDROID} KAKAOTALK 10.8.0`

const env = (overrides) => ({
  userAgent: ANDROID,
  maxTouchPoints: 5,
  standalone: false,
  promptAvailable: false,
  ...overrides,
})

test('설치한 앱 안에서는 설치를 권하지 않는다', () => {
  assert.equal(installPath(env({ standalone: true, promptAvailable: true })), 'installed')
})

test('브라우저가 설치 신호를 주면 버튼으로 설치한다', () => {
  assert.equal(installPath(env({ promptAvailable: true })), 'prompt')
})

test('아이폰은 공유 메뉴에서 직접 추가한다', () => {
  assert.equal(installPath(env({ userAgent: IPHONE })), 'ios-manual')
})

test('아이패드는 Mac 으로 자기를 소개해도 터치로 가린다', () => {
  assert.equal(isIos({ userAgent: MAC, maxTouchPoints: 5 }), true)
  assert.equal(isIos({ userAgent: MAC, maxTouchPoints: 0 }), false)
  assert.equal(installPath(env({ userAgent: MAC, maxTouchPoints: 5 })), 'ios-manual')
})

test('앱 안 브라우저에서는 바깥 브라우저로 안내한다', () => {
  assert.equal(installPath(env({ userAgent: KAKAO })), 'in-app-browser')
  assert.equal(installPath(env({ userAgent: `${IPHONE} Instagram 300.0` })), 'in-app-browser')
})

test('신호가 없는 브라우저는 설치를 약속하지 않는다', () => {
  assert.equal(installPath(env({})), 'unsupported')
  assert.equal(installPath(env({ userAgent: MAC, maxTouchPoints: 0 })), 'unsupported')
})

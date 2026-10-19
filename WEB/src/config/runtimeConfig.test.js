import assert from 'node:assert/strict'
import test from 'node:test'

import {
  EMPTY_RUNTIME_CONFIG,
  RUNTIME_CONFIG_KEYS,
  classifyConfigResponse,
  parseRuntimeConfig,
} from './runtimeConfig.ts'

test('키 목록은 .env 레포 <env>/frontend/.env 의 KEY 와 같다', () => {
  assert.deepEqual([...RUNTIME_CONFIG_KEYS], [
    'API_BASE_URL',
    'GOOGLE_WEB_CLIENT_ID',
    'KAKAO_JS_KEY',
    'PORTONE_STORE_ID',
    'PORTONE_PAYMENT_CHANNEL_KEY',
    'PORTONE_PAYMENT_CHANNEL_TYPE',
    'PORTONE_IDENTITY_CHANNEL_KEY',
  ])
  assert.deepEqual(EMPTY_RUNTIME_CONFIG, {
    API_BASE_URL: '',
    GOOGLE_WEB_CLIENT_ID: '',
    KAKAO_JS_KEY: '',
    PORTONE_STORE_ID: '',
    PORTONE_PAYMENT_CHANNEL_KEY: '',
    PORTONE_PAYMENT_CHANNEL_TYPE: '',
    PORTONE_IDENTITY_CHANNEL_KEY: '',
  })
})

test('알려진 키를 문자열 그대로 받는다', () => {
  const parsed = parseRuntimeConfig({
    API_BASE_URL: 'https://api.example.com',
    GOOGLE_WEB_CLIENT_ID: 'g.apps.googleusercontent.com',
    KAKAO_JS_KEY: 'k',
    PORTONE_STORE_ID: 'store-test',
    PORTONE_PAYMENT_CHANNEL_KEY: 'channel-pay',
    PORTONE_PAYMENT_CHANNEL_TYPE: 'LIVE',
    PORTONE_IDENTITY_CHANNEL_KEY: 'channel-identity',
  })
  assert.deepEqual(parsed, {
    API_BASE_URL: 'https://api.example.com',
    GOOGLE_WEB_CLIENT_ID: 'g.apps.googleusercontent.com',
    KAKAO_JS_KEY: 'k',
    PORTONE_STORE_ID: 'store-test',
    PORTONE_PAYMENT_CHANNEL_KEY: 'channel-pay',
    PORTONE_PAYMENT_CHANNEL_TYPE: 'LIVE',
    PORTONE_IDENTITY_CHANNEL_KEY: 'channel-identity',
  })
})

test('없는 키는 빈 문자열이고 모르는 키는 무시한다 — dev 는 API_BASE_URL 이 없다(same-origin)', () => {
  assert.deepEqual(parseRuntimeConfig({}), EMPTY_RUNTIME_CONFIG)
  const parsed = parseRuntimeConfig({ GOOGLE_WEB_CLIENT_ID: 'g', KAKAO_JS_KEY: 'k', SOMETHING_ELSE: 'x' })
  assert.deepEqual(parsed, {
    API_BASE_URL: '',
    GOOGLE_WEB_CLIENT_ID: 'g',
    KAKAO_JS_KEY: 'k',
    PORTONE_STORE_ID: '',
    PORTONE_PAYMENT_CHANNEL_KEY: '',
    PORTONE_PAYMENT_CHANNEL_TYPE: '',
    PORTONE_IDENTITY_CHANNEL_KEY: '',
  })
  assert.equal('SOMETHING_ELSE' in parsed, false)
})

test('객체가 아니거나 값이 문자열이 아니면 throw — 잘못 게시된 파일을 조용히 삼키지 않는다', () => {
  for (const bad of [null, undefined, [], 'x', 42, true]) {
    assert.throws(() => parseRuntimeConfig(bad), /config/)
  }
  assert.throws(() => parseRuntimeConfig({ KAKAO_JS_KEY: 1 }), /KAKAO_JS_KEY/)
  assert.throws(() => parseRuntimeConfig({ API_BASE_URL: null }), /API_BASE_URL/)
})

test('200 + JSON 만 ok 다', () => {
  assert.equal(classifyConfigResponse(200, 'application/json'), 'ok')
  assert.equal(classifyConfigResponse(200, 'application/json; charset=utf-8'), 'ok')
})

test('SPA 폴백(200 + text/html)은 "없음"으로 분류한다 — CloudFront 가 404 를 index.html 로 바꾼다', () => {
  assert.equal(classifyConfigResponse(200, 'text/html; charset=utf-8'), 'not-json')
  assert.equal(classifyConfigResponse(200, null), 'not-json')
  assert.equal(classifyConfigResponse(200, ''), 'not-json')
})

test('2xx 가 아니면 http-error — content-type 이 JSON 이어도', () => {
  assert.equal(classifyConfigResponse(404, 'application/json'), 'http-error')
  assert.equal(classifyConfigResponse(500, 'application/json'), 'http-error')
  assert.equal(classifyConfigResponse(304, 'application/json'), 'http-error')
})

import assert from 'node:assert/strict'
import test from 'node:test'
import { serverErrorMessage } from './serverErrorMessage.ts'

const dict = {
  'paid.insufficient': 'Not enough credits.',
  'error.sendFailed': 'Failed to send.',
  'error.loginRequired': 'Please sign in.',
}
const en = (key) => dict[key] ?? key

test('한국어 화면은 서버 문장을 그대로 쓴다', () => {
  assert.equal(serverErrorMessage('ko-KR', 402, 'INSUFFICIENT_CREDIT', '크레딧이 부족합니다.', (k) => k), '크레딧이 부족합니다.')
  assert.equal(serverErrorMessage('ko-KR', 401, null, null, (k) => k), 'error.loginRequired')
})

test('다른 언어 화면은 아는 코드를 번역 문구로 바꾼다', () => {
  assert.equal(serverErrorMessage('en-US', 402, 'INSUFFICIENT_CREDIT', '크레딧이 부족합니다.', en), 'Not enough credits.')
})

test('모르는 코드의 한국어 문장은 상태별 일반 문구로, 한국어가 아닌 문장은 그대로', () => {
  assert.equal(serverErrorMessage('ja-JP', 500, 'SOMETHING', '서버 오류입니다', en), 'Failed to send.')
  assert.equal(serverErrorMessage('en-US', 401, null, '로그인 필요', en), 'Please sign in.')
  assert.equal(serverErrorMessage('en-US', 422, null, 'field required', en), 'field required')
  assert.equal(serverErrorMessage('hi-IN', 500, null, null, en), 'Failed to send.')
})

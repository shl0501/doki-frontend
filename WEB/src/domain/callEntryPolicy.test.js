import assert from 'node:assert/strict'
import test from 'node:test'

import { routeForCall } from './callEntryPolicy.ts'

// iOS CallStageTests 미러 (CallEntryPolicy 부분)

test('관계 캐시가 비었으면 서버 단계를 기다린다(null)', () => {
  assert.equal(routeForCall(null, null), null)
})

test('아는 도전 단계는 픽커로 간다', () => {
  assert.equal(routeForCall(1, null), 'stagePicker')
  assert.equal(routeForCall(2, null), 'stagePicker')
})

test('콜드 스타트에서 서버가 여자친구를 주면 바로 건다', () => {
  assert.equal(routeForCall(null, 3), 'girlfriend')
})

test('콜드 스타트에서 서버가 도전 단계를 주면 픽커로 간다', () => {
  assert.deepEqual(
    [0, 1, 2].map((stage) => routeForCall(null, stage)),
    ['stagePicker', 'stagePicker', 'stagePicker'],
  )
})

test('캐시된 여자친구는 서버가 낮은 값을 줘도 내려가지 않는다', () => {
  assert.equal(routeForCall(3, 0), 'girlfriend')
})

test('여자친구 단계 번호는 원격 설정으로 바뀔 수 있다', () => {
  assert.equal(routeForCall(null, 3, 4), 'stagePicker')
  assert.equal(routeForCall(4, null, 4), 'girlfriend')
})

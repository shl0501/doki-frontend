import assert from 'node:assert/strict'
import test from 'node:test'
import { appOnlyFeatureFrom, appOnlyPreregisterPath } from './appOnlyFeature.ts'

test('앱 전용 기능 진입점은 홈의 사전신청 창으로 간다', () => {
  assert.equal(appOnlyPreregisterPath('chat'), '/home?preregister=chat')
  assert.equal(appOnlyPreregisterPath('morning_call'), '/home?preregister=morning_call')
})

test('홈은 어느 기능에서 왔는지 읽고, 모르는 값은 버린다', () => {
  assert.equal(appOnlyFeatureFrom('?preregister=chat'), 'chat')
  assert.equal(appOnlyFeatureFrom('?preregister=morning_call&x=1'), 'morning_call')
  assert.equal(appOnlyFeatureFrom('?preregister=shorts'), null)
  assert.equal(appOnlyFeatureFrom(''), null)
  // 경로와 쿼리가 한 바퀴 돈다.
  const path = appOnlyPreregisterPath('chat')
  assert.equal(appOnlyFeatureFrom(path.slice(path.indexOf('?'))), 'chat')
})

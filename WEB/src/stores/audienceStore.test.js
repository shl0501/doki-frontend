import assert from 'node:assert/strict'
import test from 'node:test'
import { readFileSync } from 'node:fs'
import vm from 'node:vm'
import ts from 'typescript'
import { create } from 'zustand'

function store(me) {
  const exports = {}
  const source = readFileSync(new URL('./audienceStore.ts', import.meta.url), 'utf8')
  const compiled = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS } }).outputText
  vm.runInNewContext(compiled, {
    exports,
    require: (name) => name === 'zustand' ? { create } : { identityVerificationApi: { me } },
  })
  return exports.useAudienceStore
}
function deferred() {
  let resolve, reject
  const promise = new Promise((yes, no) => { resolve = yes; reject = no })
  return { promise, resolve, reject }
}

test('연령 확인 저장 뒤 늦은 이전 조회가 다시 잠그지 않는다', async () => {
  const pending = deferred()
  const audience = store(() => pending.promise)
  const refresh = audience.getState().refresh(true)
  audience.getState().markAdultVerified()
  pending.resolve({ adult_gate: 'self_declare' })
  await refresh
  assert.equal(audience.getState().adultVerified, true)
  assert.equal(audience.getState().adultGate, null)
})

test('로그아웃 뒤 이전 회원의 응답으로 잠금이 풀리지 않는다', async () => {
  const pending = deferred()
  const audience = store(() => pending.promise)
  const refresh = audience.getState().refresh(true)
  await audience.getState().refresh(false)
  pending.resolve({ adult_gate: null })
  await refresh
  assert.equal(audience.getState().adultVerified, false)
  assert.equal(audience.getState().adultGate, 'identity')
})

test('연령 확인 저장 뒤 늦게 실패한 조회도 결과를 덮지 않는다', async () => {
  const pending = deferred()
  const audience = store(() => pending.promise)
  const refresh = audience.getState().refresh(true)
  audience.getState().markAdultVerified()
  pending.reject(new Error('Late failure'))
  await refresh
  assert.equal(audience.getState().adultVerified, true)
})

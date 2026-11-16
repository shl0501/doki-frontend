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
  let calls = 0
  const audience = store(() => ++calls === 1 ? pending.promise : Promise.resolve({ adult_gate: 'identity' }))
  const refresh = audience.getState().refresh(true)
  await audience.getState().refresh(false)
  pending.resolve({ adult_gate: null })
  await refresh
  assert.equal(audience.getState().adultVerified, false)
  assert.equal(audience.getState().adultGate, 'identity')
})

test('비로그인도 서버가 접근을 허용하면 본인인증 잠금을 표시하지 않는다', async () => {
  const audience = store(async () => ({ verified: false, is_adult: false, adult_gate: null, viewer_country: 'KR' }))
  await audience.getState().refresh(false)
  assert.equal(audience.getState().adultVerified, true)
  assert.equal(audience.getState().adultGate, null)
})

test('본인인증 요구를 꺼도 서버의 지역·미성년 제한은 표시한다', async () => {
  for (const gate of ['blocked', 'underage']) {
    const audience = store(async () => ({ adult_gate: gate }))
    await audience.getState().refresh(false)
    assert.equal(audience.getState().adultVerified, false)
    assert.equal(audience.getState().adultGate, gate)
  }
})

test('비로그인 접근 조회가 실패하면 잠긴 상태를 유지한다', async () => {
  const audience = store(async () => { throw new Error('Unavailable') })
  await audience.getState().refresh(false)
  assert.equal(audience.getState().adultVerified, false)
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

import assert from 'node:assert/strict'
import test from 'node:test'
import { readFileSync } from 'node:fs'
import vm from 'node:vm'
import ts from 'typescript'
import { create } from 'zustand'

// 서버 동의 조회가 실패했을 때의 폴백이 신규 가입자를 동의 없이 통과시키지 않는지 본다.
function store(consentApi, storage = new Map()) {
  const localStorage = {
    getItem: (key) => (storage.has(key) ? storage.get(key) : null),
    setItem: (key, value) => { storage.set(key, String(value)) },
    removeItem: (key) => { storage.delete(key) },
  }
  const exports = {}
  const source = readFileSync(new URL('./consentStore.ts', import.meta.url), 'utf8')
  const compiled = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS } }).outputText
  vm.runInNewContext(compiled, {
    exports, localStorage, Map, Set, JSON, Number, Math, Boolean,
    require: (name) => (name === 'zustand' ? { create } : { consentApi }),
  })
  return { consent: exports.useConsentStore, storage }
}

const offline = { get: async () => { throw new Error('network') } }
const noConsent = { get: async () => ({ current_version: 1, consent: null }) }

test('신규 가입 직후 조회가 실패하면 프로필 저장(isNewUser=false) 뒤에도 동의를 요구한다', async () => {
  const { consent } = store(offline)
  consent.getState().markPending(7)
  await consent.getState().hydrate(7)
  assert.equal(consent.getState().requiresConsent(7, false), true)
  assert.equal(consent.getState().hasAgreedRequiredTerms(7), false)
})

test('서버가 동의 없음이라 한 뒤 다시 켜서 조회가 실패해도 동의를 요구한다', async () => {
  const first = store(noConsent)
  await first.consent.getState().hydrate(7)
  assert.equal(first.consent.getState().requiresConsent(7, false), true)

  const restarted = store(offline, first.storage)
  await restarted.consent.getState().hydrate(7)
  assert.equal(restarted.consent.getState().requiresConsent(7, false), true)
})

test('동의를 마친 기록은 신규 표시로 덮이지 않는다', async () => {
  const accepted = {
    get: async () => { throw new Error('network') },
    accept: async (version) => ({
      current_version: 1,
      consent: { terms_version: version, required_terms_agreed_at: '2026-10-21T00:00:00Z', marketing_opt_in: false },
    }),
  }
  const { consent, storage } = store(accepted)
  consent.getState().markPending(7)
  assert.equal(await consent.getState().completeConsent(7, false), true)
  consent.getState().markPending(7)

  const restarted = store(offline, storage)
  await restarted.consent.getState().hydrate(7)
  assert.equal(restarted.consent.getState().requiresConsent(7, false), false)
})

test('기록이 없는 기존 회원은 조회 실패만으로 막지 않는다', async () => {
  const { consent } = store(offline)
  await consent.getState().hydrate(7)
  assert.equal(consent.getState().requiresConsent(7, false), false)
})

import assert from 'node:assert/strict'
import test from 'node:test'
import { readFileSync } from 'node:fs'
import vm from 'node:vm'
import ts from 'typescript'

// 실제 memberApi → client → HTTP 경계를 실행하고 네트워크만 대체한다.
function account({ preferred_locale = null, content_locale = 'ko', failContent = false, guest = false, delayMe = false, delayContent = null } = {}) {
  const member = { id: 7, email: null, nickname: 'Member', credit_balance: 0, following_count: 0, preferred_locale, content_locale }
  let currentMember = member
  const token = { accessToken: guest ? 'test-guest-token' : 'test-member-token', isGuest: guest, member: { id: 7 } }
  let locale = 'hi-IN'
  let releaseMe
  let releaseContent
  const meGate = new Promise(resolve => { releaseMe = resolve })
  const contentGate = new Promise(resolve => { releaseContent = resolve })
  let meStarted
  let contentStarted
  const meRead = new Promise(resolve => { meStarted = resolve })
  const contentRead = new Promise(resolve => { contentStarted = resolve })
  const requests = []
  const cache = new Map()
  const externals = {
    '../config/env': { API_BASE_URL: 'https://example.invalid' },
    '../config/constants': { DEFAULT_TIMEOUT_MS: 1000, CHARACTER_PROFILE_TIMEOUT_MS: 1000 },
    './guestSession': { guestSession: { ensure: async () => {}, awaitInFlight: async () => {} } },
    './tokenStore': { tokenStore: token },
    '../i18n/locale': { getLocale: () => locale, translate: (_, key) => key },
    '../domain/serverErrorMessage': { serverErrorMessage: () => 'Preference rejected' },
  }
  function load(url) {
    if (cache.has(url.href)) return cache.get(url.href)
    const exports = {}
    cache.set(url.href, exports)
    const source = readFileSync(url, 'utf8')
    const compiled = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS } }).outputText
    vm.runInNewContext(compiled, {
      exports, URLSearchParams, AbortController, DOMException,
      window: { setTimeout, clearTimeout },
      require: name => externals[name] ?? load(new URL(`${name}.ts`, url)),
      fetch: async (url, options) => {
        const path = new URL(url).pathname
        const body = options.body ? JSON.parse(options.body) : null
        requests.push({ url, method: options.method, body, headers: options.headers, cache: options.cache })
        assert.equal(options.headers.Authorization, `Bearer ${token.accessToken}`)
        const targetMember = currentMember
        if (path === '/api/v1/members/me') {
          const snapshot = { ...targetMember }
          meStarted()
          if (delayMe) await meGate
          return Response.json(snapshot)
        }
        if (path === '/api/v1/members/me/preferences') {
          assert.equal(options.method, 'PATCH')
          assert.equal(Object.keys(body).length, 1, '서버는 두 언어를 별도 PATCH로 받는다')
          if (failContent && Object.hasOwn(body, 'content_locale')) return new Response('{}', { status: 503 })
          if (body.content_locale === delayContent) {
            contentStarted()
            await contentGate
          }
          Object.assign(targetMember, body)
          return Response.json(body)
        }
        if (path.endsWith('/calls')) return Response.json({ locale: targetMember.content_locale })
        return Response.json(targetMember)
      },
    }, { filename: url.pathname })
    return exports
  }
  return { member, requests, api: load(new URL('./memberApi.ts', import.meta.url)).memberApi, load,
    setLocale: value => { locale = value }, releaseMe, releaseContent, meRead, contentRead,
    setFailure: value => { failContent = value },
    switchAccount: values => {
      currentMember = { ...member, ...values }
      token.member = { id: values.id }
      token.accessToken = 'test-other-member-token'
      return currentMember
    } }
}

test('Hindi UI preference persists hi content language through the account HTTP boundary', async () => {
  const state = account()
  await state.api.updatePreferences({ preferred_locale: 'hi-IN' })
  const saved = await state.api.me()
  assert.equal(saved.content_locale, 'hi')
  assert.equal(saved.preferred_locale, 'hi-IN')
  assert.deepEqual(state.requests.filter(r => r.method === 'PATCH').map(r => r.body), [
    { content_locale: 'hi' }, { preferred_locale: 'hi-IN' },
  ])
})

test('Existing UI languages still save their corresponding account content language', async () => {
  for (const [ui, content] of [['ko-KR', 'ko'], ['en-US', 'en'], ['ja-JP', 'ja']]) {
    const state = account({ content_locale: 'hi' })
    await state.api.updatePreferences({ preferred_locale: ui })
    assert.equal((await state.api.me()).content_locale, content)
  }
})

test('A rejected content preference rejects the save before publishing the UI preference', async () => {
  const state = account({ failContent: true })
  await assert.rejects(state.api.updatePreferences({ preferred_locale: 'hi-IN' }))
  assert.equal(state.member.preferred_locale, null)
})

test('Hindi story requests use the content locale code and preserve cache bypass', async () => {
  const state = account()
  const { characterApi } = state.load(new URL('./characterApi.ts', import.meta.url))
  await characterApi.profile(7)
  const request = state.requests[0]
  const url = new URL(request.url)
  assert.equal(url.searchParams.get('locale'), 'hi')
  assert.equal(url.searchParams.has('localize'), false)
  assert.equal(request.cache, 'no-store')
  assert.equal(request.headers['Cache-Control'], 'no-cache')
})

test('First account synchronization saves the detected Hindi language to both preferences', async () => {
  const state = account()
  assert.equal(await state.api.syncPreferences('hi-IN'), 'hi-IN')
  const saved = await state.api.me()
  assert.equal(saved.preferred_locale, 'hi-IN')
  assert.equal(saved.content_locale, 'hi')
})

test('Stored Hindi UI preference repairs a legacy Korean content preference', async () => {
  const state = account({ preferred_locale: 'hi-IN' })
  assert.equal(await state.api.syncPreferences('en-US'), 'hi-IN')
  assert.equal((await state.api.me()).content_locale, 'hi')
  assert.deepEqual(state.requests.filter(r => r.method === 'PATCH').map(r => r.body), [{ content_locale: 'hi' }])
})

test('Already synchronized account does not rewrite preferences', async () => {
  const state = account({ preferred_locale: 'hi-IN', content_locale: 'hi' })
  assert.equal(await state.api.syncPreferences('ja-JP'), 'hi-IN')
  assert.equal(state.requests.filter(r => r.method === 'PATCH').length, 0)
})

test('Unsupported account UI locale falls back to the current supported locale', async () => {
  const state = account({ preferred_locale: 'fr-FR' })
  assert.equal(await state.api.syncPreferences('hi-IN'), 'hi-IN')
  assert.equal((await state.api.me()).content_locale, 'hi')
})

test('A delayed account restoration cannot overwrite a newer language choice', async () => {
  const state = account({ preferred_locale: 'hi-IN', delayMe: true })
  const restoring = state.api.syncPreferences('hi-IN')
  await state.meRead
  state.setLocale('ja-JP')
  await state.api.updatePreferences({ preferred_locale: 'ja-JP' })
  state.releaseMe()
  assert.equal(await restoring, 'ja-JP')
  assert.equal(state.member.content_locale, 'ja')
  assert.equal(state.member.preferred_locale, 'ja-JP')
})

test('Rapid language saves preserve the latest complete preference pair', async () => {
  const state = account({ delayContent: 'hi' })
  const first = state.api.updatePreferences({ preferred_locale: 'hi-IN' })
  await state.contentRead
  state.setLocale('ja-JP')
  const latest = state.api.updatePreferences({ preferred_locale: 'ja-JP' })
  await new Promise(resolve => setImmediate(resolve))
  state.releaseContent()
  await Promise.all([first, latest])
  assert.equal(state.member.content_locale, 'ja')
  assert.equal(state.member.preferred_locale, 'ja-JP')
})

test('Guest Hindi selection is saved before a new call pins its language', async () => {
  const state = account({ guest: true })
  const { callApi } = state.load(new URL('./callApi.ts', import.meta.url))
  assert.equal((await callApi.start(7)).locale, 'hi')
  assert.equal(state.member.content_locale, 'hi')
  assert.equal(state.member.preferred_locale, null)
  assert.deepEqual(state.requests.filter(r => r.method === 'PATCH').map(r => r.body), [{ content_locale: 'hi' }])
})

test('A new member call waits for an in-flight language save', async () => {
  const state = account({ delayContent: 'ja' })
  state.setLocale('ja-JP')
  const saving = state.api.updatePreferences({ preferred_locale: 'ja-JP' })
  await state.contentRead
  const { callApi } = state.load(new URL('./callApi.ts', import.meta.url))
  const starting = callApi.start(7)
  await new Promise(resolve => setImmediate(resolve))
  assert.equal(state.requests.some(r => new URL(r.url).pathname.endsWith('/calls')), false)
  state.releaseContent()
  await saving
  assert.equal((await starting).locale, 'ja')
})

test('A failed guest language save prevents a call in the wrong language', async () => {
  const state = account({ guest: true, failContent: true })
  const { callApi } = state.load(new URL('./callApi.ts', import.meta.url))
  await assert.rejects(callApi.start(7))
  assert.equal(state.requests.some(r => new URL(r.url).pathname.endsWith('/calls')), false)
})

test('A cancelled restoration write does not block later calls', async () => {
  const state = account()
  const controller = new AbortController()
  controller.abort()
  await assert.rejects(state.api.updateContentLocale('hi', controller.signal), { name: 'AbortError' })
  const { callApi } = state.load(new URL('./callApi.ts', import.meta.url))
  await callApi.start(7)
  assert.equal(state.requests.some(r => new URL(r.url).pathname.endsWith('/calls')), true)
  assert.equal(state.requests.some(r => r.method === 'PATCH'), false)
})

test('A member call waits for the full restoration including its delayed GET', async () => {
  const state = account({ preferred_locale: 'hi-IN', delayMe: true })
  const restoring = state.api.syncPreferences('hi-IN')
  await state.meRead
  const { callApi } = state.load(new URL('./callApi.ts', import.meta.url))
  const starting = callApi.start(7)
  await new Promise(resolve => setImmediate(resolve))
  const startedTooEarly = state.requests.some(r => new URL(r.url).pathname.endsWith('/calls'))
  state.releaseMe()
  await restoring
  const call = await starting
  assert.equal(startedTooEarly, false)
  assert.equal(call.locale, 'hi')
})

test('A call retries a failed language save after the network recovers', async () => {
  const state = account({ failContent: true })
  await assert.rejects(state.api.updatePreferences({ preferred_locale: 'hi-IN' }))
  state.setFailure(false)
  const { callApi } = state.load(new URL('./callApi.ts', import.meta.url))
  assert.equal((await callApi.start(7)).locale, 'hi')
  assert.equal(state.member.preferred_locale, 'hi-IN')
})

test('Queued writes from one account cannot be sent with another account token', async () => {
  const state = account({ delayContent: 'hi' })
  const first = state.api.updatePreferences({ preferred_locale: 'hi-IN' })
  const firstRejected = assert.rejects(first, { name: 'AbortError' })
  await state.contentRead
  const queued = state.api.updatePreferences({ preferred_locale: 'ja-JP' })
  const queuedRejected = assert.rejects(queued, { name: 'AbortError' })
  const other = state.switchAccount({ id: 8, preferred_locale: 'en-US', content_locale: 'ko' })
  state.setLocale('en-US')
  const restoring = state.api.syncPreferences('en-US')
  state.releaseContent()
  await Promise.all([firstRejected, queuedRejected, restoring])
  assert.equal(other.content_locale, 'en')
  assert.equal(other.preferred_locale, 'en-US')
  assert.equal(state.requests.some(r => r.headers.Authorization === 'Bearer test-other-member-token'
    && (r.body?.content_locale === 'ja' || r.body?.preferred_locale === 'hi-IN')), false)
})

test('A child call effect that runs before account restoration still waits for Hindi pinning', async () => {
  const state = account({ preferred_locale: 'hi-IN', delayMe: true })
  const { callApi } = state.load(new URL('./callApi.ts', import.meta.url))
  const starting = callApi.start(7)
  const restoring = state.api.syncPreferences('hi-IN')
  await state.meRead
  await new Promise(resolve => setImmediate(resolve))
  const startedTooEarly = state.requests.some(r => new URL(r.url).pathname.endsWith('/calls'))
  state.releaseMe()
  await restoring
  const call = await starting
  assert.equal(startedTooEarly, false)
  assert.equal(call.locale, 'hi')
})

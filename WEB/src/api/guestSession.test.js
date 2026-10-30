import assert from 'node:assert/strict'
import test from 'node:test'
import { readFileSync } from 'node:fs'
import vm from 'node:vm'
import ts from 'typescript'

// 같은 origin 의 탭 둘: localStorage(토큰)와 Web Locks 는 함께 쓰고, 모듈 상태는 탭마다 따로다.
// 서버는 리프레시 토큰을 한 번만 회전한다. 늦게 온 같은 토큰은 앞 요청이 끝난 뒤 401 이다.
function browser() {
  const storage = { accessToken: 'expired-access', refreshToken: 'r0', member: { id: 7 }, isGuest: false, isNewUser: false }
  const tokenStore = {
    get accessToken() { return storage.accessToken },
    get refreshToken() { return storage.refreshToken },
    get member() { return storage.member },
    get isGuest() { return storage.isGuest },
    save(session, asGuest) {
      storage.isGuest = asGuest
      storage.accessToken = session.access_token
      if (session.refresh_token) storage.refreshToken = session.refresh_token
      storage.member = session.member
    },
    clear() {
      Object.assign(storage, { accessToken: null, refreshToken: null, member: null, isGuest: false })
    },
  }

  let held = Promise.resolve()
  const locks = {
    request(_name, task) {
      const run = held.then(() => task())
      held = run.catch(() => {})
      return run
    },
  }

  const valid = new Set(['r0'])
  let rotated = 0
  let previous = Promise.resolve()
  const refreshCalls = []
  async function fetch(url, options) {
    const { refresh_token } = JSON.parse(options.body)
    refreshCalls.push(refresh_token)
    const before = previous
    let done
    previous = new Promise(resolve => { done = resolve })
    await before
    await new Promise(resolve => setTimeout(resolve, 10))
    try {
      if (!valid.delete(refresh_token)) return { ok: false, status: 401, json: async () => ({}) }
      const next = `r${++rotated}`
      valid.add(next)
      return { ok: true, status: 200, json: async () => ({ access_token: `a${rotated}`, refresh_token: next, member: { id: 7 } }) }
    } finally {
      done()
    }
  }

  function openTab() {
    const source = readFileSync(new URL('./guestSession.ts', import.meta.url), 'utf8')
    const compiled = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS } }).outputText
    const exports = {}
    const externals = {
      '../config/env': { API_BASE_URL: 'https://example.invalid' },
      '../config/constants': { DEFAULT_TIMEOUT_MS: 1000 },
      './tokenStore': { tokenStore },
    }
    vm.runInNewContext(compiled, {
      exports, AbortController, fetch,
      navigator: { locks },
      window: { setTimeout, clearTimeout },
      require: name => externals[name],
    })
    return exports.guestSession
  }

  return { storage, refreshCalls, openTab }
}

test('탭 둘이 같은 리프레시 토큰으로 동시에 회전해도 회원 세션이 살아 있다', async () => {
  const { storage, refreshCalls, openTab } = browser()
  const first = openTab()
  const second = openTab()
  let ended = 0
  second.onSessionEnded(() => { ended += 1 })

  await Promise.all([first.refresh(), second.refresh()])

  assert.deepEqual(refreshCalls, ['r0'])
  assert.equal(ended, 0)
  assert.equal(storage.refreshToken, 'r1')
  assert.equal(storage.accessToken, 'a1')
  assert.deepEqual(storage.member, { id: 7 })
})

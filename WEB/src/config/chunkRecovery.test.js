import assert from 'node:assert/strict'
import test from 'node:test'
import { installChunkRecovery } from './chunkRecovery.ts'

function browser(storage = new Map()) {
  const target = new EventTarget()
  let reloads = 0
  target.location = { reload: () => { reloads += 1 } }
  target.sessionStorage = {
    getItem: (key) => storage.get(key) ?? null,
    setItem: (key, value) => storage.set(key, value),
  }
  return { target, reloads: () => reloads }
}

function fail(target, message = '') {
  const event = new Event('vite:preloadError', { cancelable: true })
  if (message) Object.defineProperty(event, 'payload', { value: new Error(message) })
  target.dispatchEvent(event)
  return event.defaultPrevented
}

test('chunk 로딩 실패는 한 번 새로고침하고 중복 오류는 억제한다', () => {
  const page = browser()
  installChunkRecovery(page.target, 'build-1')
  assert.equal(fail(page.target), true)
  assert.equal(fail(page.target), true)
  assert.equal(page.reloads(), 1)
})

test('같은 빌드의 재실패는 오류 경계로 넘기고 다음 빌드는 복구할 수 있다', () => {
  const storage = new Map()
  const first = browser(storage)
  installChunkRecovery(first.target, 'build-1')
  fail(first.target)

  const reloaded = browser(storage)
  installChunkRecovery(reloaded.target, 'build-1')
  assert.equal(fail(reloaded.target), false)
  assert.equal(reloaded.reloads(), 0)

  const next = browser(storage)
  installChunkRecovery(next.target, 'build-2')
  assert.equal(fail(next.target), true)
  assert.equal(next.reloads(), 1)
})

test('오래 열린 같은 빌드도 다른 청크가 사라지면 다시 한 번 복구한다', () => {
  const storage = new Map()
  const first = browser(storage)
  installChunkRecovery(first.target, 'build-1')
  fail(first.target, 'ShortsGridPage-old.js')

  const sameFailure = browser(storage)
  installChunkRecovery(sameFailure.target, 'build-1')
  assert.equal(fail(sameFailure.target, 'ShortsGridPage-old.js'), false)
  assert.equal(sameFailure.reloads(), 0)

  const laterDeployment = browser(storage)
  installChunkRecovery(laterDeployment.target, 'build-1')
  assert.equal(fail(laterDeployment.target, 'ProfilePage-old.js'), true)
  assert.equal(laterDeployment.reloads(), 1)
})

test('저장소가 차단되어도 무한 새로고침 없이 오류 화면으로 넘긴다', () => {
  const page = browser()
  Object.defineProperty(page.target, 'sessionStorage', { get() { throw new Error('blocked') } })
  installChunkRecovery(page.target, 'build-1')
  assert.equal(fail(page.target), false)
  assert.equal(page.reloads(), 0)
})

test('리스너를 해제할 수 있다', () => {
  const page = browser()
  const uninstall = installChunkRecovery(page.target, 'build-1')
  uninstall()
  assert.equal(fail(page.target), false)
  assert.equal(page.reloads(), 0)
})

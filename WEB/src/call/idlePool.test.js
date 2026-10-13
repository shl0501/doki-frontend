import assert from 'node:assert/strict'
import test from 'node:test'

import { nextIdleIndex, playableIdlePool } from './idlePool.ts'

const cached = (set) => (url) => set.has(url)
const blob = (url) => 'blob:' + url

test('받아 둔 대기 영상만 풀에 넣는다', () => {
  assert.deepEqual(playableIdlePool(['a', 'b', 'c'], cached(new Set(['a'])), blob), ['blob:a'])
  assert.deepEqual(playableIdlePool(['a', 'b', 'c'], cached(new Set(['a', 'c'])), blob), ['blob:a', 'blob:c'])
})

test('아무것도 못 받았으면 첫 편 하나만 스트리밍한다', () => {
  assert.deepEqual(playableIdlePool(['a', 'b'], cached(new Set()), blob), ['a'])
  assert.deepEqual(playableIdlePool([], cached(new Set()), blob), [])
})

test('풀이 늘어도 지금 틀던 편을 이어 간다', () => {
  assert.equal(nextIdleIndex(['blob:a', 'blob:c'], 1, ['blob:a', 'blob:b', 'blob:c']), 2)
  assert.equal(nextIdleIndex(['blob:a'], 0, ['blob:a', 'blob:b']), 0)
})

test('틀던 편이 새 풀에 없으면 처음부터', () => {
  assert.equal(nextIdleIndex(['blob:a'], 0, ['blob:x', 'blob:y']), 0)
  assert.equal(nextIdleIndex([], 0, ['blob:x']), 0)
})


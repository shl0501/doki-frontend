import assert from 'node:assert/strict'
import test from 'node:test'
import { appendUniqueShorts, shortsPlaybackPages, restoredGridTop } from './shortsContinuity.ts'
const feed = ids => ids.map(id => ({ id }))
test('opening the last loaded short does not repeat it while another server page exists', () => {
  assert.deepEqual(shortsPlaybackPages(feed([1, 2, 3]), 3, 20, true).map(p => p.item.id), [3])
  assert.deepEqual(shortsPlaybackPages(feed([1, 2, 3, 4, 5]), 3, 20, true).map(p => p.item.id), [3, 4, 5])
})
test('after the last server page, replay starts at the beginning of the feed, not the tapped suffix', () => {
  const pages = shortsPlaybackPages(feed([1, 2, 3]), 3, 2, false)
  assert.deepEqual(pages.map(p => p.item.id), [3, 1, 2, 3])
  assert.equal(new Set(pages.map(p => p.uid)).size, pages.length)
})
test('overlapping pages and duplicates within a response produce unique stable items', () => {
  assert.deepEqual(appendUniqueShorts(feed([1, 2]), feed([2, 3, 3, 4])).map(i => i.id), [1, 2, 3, 4])
})
test('back without swiping preserves the selected tile offset, including later grid cycles', () => {
  const saved = { top: 2500, itemId: 42, tileKey: '2-42', offset: 150, cycles: 3 }
  assert.equal(restoredGridTop(saved, 42, 2650, 200, 800), 2500)
  assert.equal(restoredGridTop(saved, 42, 2700, 200, 800), 2550)
  assert.equal(restoredGridTop(saved, 99, 3100, 200, 800), 2800)
  assert.equal(restoredGridTop(saved, 99, null, 200, 800), 2500)
})

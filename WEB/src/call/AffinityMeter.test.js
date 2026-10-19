import assert from 'node:assert/strict'
import { after, test } from 'node:test'
import { fileURLToPath } from 'node:url'
import { createElement } from 'react'
import { renderToStaticMarkup } from 'react-dom/server'
import { createServer } from 'vite'

const originalWindow = globalThis.window
globalThis.window = { localStorage: { getItem: () => 'ko-KR' } }
after(() => { globalThis.window = originalWindow })

const server = await createServer({
  root: fileURLToPath(new URL('../../', import.meta.url)),
  server: { middlewareMode: true, watch: null, ws: false, hmr: false },
  appType: 'custom',
})
after(() => server.close())
const { AffinityMeter } = await server.ssrLoadModule('/src/call/AffinityMeter.tsx')
const { LocaleProvider } = await server.ssrLoadModule('/src/i18n/LocaleProvider.tsx')
const assessment = {
  score: 42, target: 50, rulesVersion: 'affinity-rules-v1',
  lastTurn: { turnNo: 6, turnTotal: 7, topCategory: 'CARE' },
}
const render = (usedTurns, value = assessment) => renderToStaticMarkup(
  createElement(LocaleProvider, null, createElement(AffinityMeter, { affinity: value, usedTurns })),
)

test('JEV score without a category renders the signed turn change', () => {
  const html = render(1, {
    score: 6, target: 50, rulesVersion: 'affinity-rules-v2',
    lastTurn: { turnNo: 1, turnTotal: 6, topCategory: null },
  })
  assert.match(html, /role="meter"/)
  assert.match(html, /aria-valuenow="6"/)
  assert.match(html, /\+6/)
})

test('sixth reply renders the score, progress and signed assessment', () => {
  const html = render(6)
  assert.match(html, /role="meter"/)
  assert.match(html, /aria-valuenow="42"/)
  assert.match(html, /width:84%/)
  assert.match(html, /\+7/)
})

test('seventh reply removes numeric hints from text, gauge and accessibility', () => {
  const html = render(7)
  assert.match(html, /role="status"/)
  assert.doesNotMatch(html, /42|50|\+7|84%|aria-value|affinity-track|affinity-delta/)
})

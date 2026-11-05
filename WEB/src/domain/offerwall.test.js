import assert from 'node:assert/strict'
import test from 'node:test'
import { earnedCredits, parseOfferwallProviders, safeOfferwallUrl } from './offerwall.ts'

test('빈 목록·배열이 아닌 응답은 꺼짐(빈 목록)이다', () => {
  assert.deepEqual(parseOfferwallProviders([]), [])
  assert.deepEqual(parseOfferwallProviders(null), [])
  assert.deepEqual(parseOfferwallProviders({ detail: 'Not Found' }), [])
})

test('열 수 있는 항목만 남긴다', () => {
  assert.deepEqual(
    parseOfferwallProviders([
      { provider: 'adnet', title: '애드넷', url: 'https://offer.example.com/wall?member=abc' },
      { provider: 'bad', title: 'x', url: 'javascript:alert(1)' },
      { provider: '', title: 'x', url: 'https://example.com' },
      { provider: 'adnet', title: '중복', url: 'https://other.example.com' },
      { provider: 'notitle', url: 'http://localhost:9000/wall' },
      'junk',
    ]),
    [
      { provider: 'adnet', title: '애드넷', url: 'https://offer.example.com/wall?member=abc' },
      { provider: 'notitle', title: 'notitle', url: 'http://localhost:9000/wall' },
    ],
  )
})

test('http(s) 주소만 받는다', () => {
  assert.equal(safeOfferwallUrl('data:text/html,hi'), null)
  assert.equal(safeOfferwallUrl('not a url'), null)
  assert.equal(safeOfferwallUrl(42), null)
  assert.equal(safeOfferwallUrl('https://a.example.com/x?k=1'), 'https://a.example.com/x?k=1')
})

test('늘어난 잔액만 알린다', () => {
  assert.equal(earnedCredits(100, 150), 50)
  assert.equal(earnedCredits(100, 100), 0)
  assert.equal(earnedCredits(100, 80), 0)
  assert.equal(earnedCredits(null, 80), 0)
})

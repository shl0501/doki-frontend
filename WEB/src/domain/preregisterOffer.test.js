import assert from 'node:assert/strict'
import test from 'node:test'

import {
  CLAIM_TTL_MS,
  activeClaim,
  discountPercent,
  parseState,
  viewFor,
} from './preregisterOffer.ts'

const NOW = 1_800_000_000_000

test('처음 온 사람에게는 신청서를 보여 준다', () => {
  assert.equal(viewFor(parseState(null), NOW), 'form')
})

test('신청을 막 마친 사람에게는 특가를 한 번 보여 준다', () => {
  const state = parseState(JSON.stringify({ registeredAt: NOW - 1000 }))
  assert.equal(viewFor(state, NOW), 'offer')
})

test('특가를 한 번 본 사람에게는 다시 보여 주지 않는다', () => {
  const state = parseState(JSON.stringify({ registeredAt: NOW - 5000, offerShownAt: NOW - 4000 }))
  assert.equal(viewFor(state, NOW), 'registered')
})

test('상품을 고른 사람은 기한 안에 결제로 돌아올 수 있다', () => {
  const state = parseState(
    JSON.stringify({
      registeredAt: NOW - 5000,
      offerShownAt: NOW - 4000,
      claim: { packageId: 102, claimedAt: NOW - 3000 },
    }),
  )
  assert.equal(activeClaim(state, NOW), 102)
  assert.equal(viewFor(state, NOW), 'checkout')
})

test('기한이 지난 선택은 사라지고 특가도 다시 열리지 않는다', () => {
  const state = parseState(
    JSON.stringify({
      registeredAt: NOW - CLAIM_TTL_MS - 5000,
      offerShownAt: NOW - CLAIM_TTL_MS - 4000,
      claim: { packageId: 102, claimedAt: NOW - CLAIM_TTL_MS },
    }),
  )
  assert.equal(activeClaim(state, NOW), null)
  assert.equal(viewFor(state, NOW), 'registered')
})

test('망가진 저장값은 처음 온 것으로 본다', () => {
  assert.equal(viewFor(parseState('{not json'), NOW), 'form')
  assert.equal(viewFor(parseState('"text"'), NOW), 'form')
  assert.deepEqual(parseState(JSON.stringify({ claim: { packageId: 'x', claimedAt: NOW } })).claim, null)
  assert.deepEqual(parseState(JSON.stringify({ claim: { packageId: 0, claimedAt: NOW } })).claim, null)
})

test('할인율은 크레딧당 값으로 견주고 내림한다', () => {
  const regular = { credits: 110, price: 1000 }
  assert.equal(discountPercent({ credits: 330, price: 2500 }, regular), 16)
  assert.equal(discountPercent({ credits: 3000, price: 18900 }, regular), 30)
})

test('정가보다 싸지 않으면 할인이라고 하지 않는다', () => {
  const regular = { credits: 110, price: 1000 }
  assert.equal(discountPercent({ credits: 110, price: 1000 }, regular), 0)
  assert.equal(discountPercent({ credits: 100, price: 1000 }, regular), 0)
  assert.equal(discountPercent({ credits: 330, price: 2500 }, null), 0)
  assert.equal(discountPercent({ credits: 330, price: 2500 }, { credits: 0, price: 1000 }), 0)
})

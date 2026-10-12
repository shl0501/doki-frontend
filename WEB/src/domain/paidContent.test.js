import assert from 'node:assert/strict'
import test from 'node:test'
import { isPaidLocked, paidOfferOf, purchaseFailureOf } from './paidContent.ts'

class ApiError extends Error {
  constructor(message, status, code = null, payload = {}) {
    super(message)
    this.status = status
    this.code = code
    this.payload = payload
  }
}

test('잠긴 유료 콘텐츠만 상품을 갖는다', () => {
  const paid = { is_paid: true, locked: true, product_id: 900, price_version: 2, unlock_cost: 30 }
  assert.deepEqual(paidOfferOf(paid), { productId: 900, priceVersion: 2, price: 30 })
  assert.equal(paidOfferOf({ ...paid, locked: false }), null, '산 것은 다시 팔지 않는다')
  assert.equal(paidOfferOf({ is_paid: false, locked: false }), null)
  assert.equal(paidOfferOf({ ...paid, product_id: null }), null, '상품이 없으면 살 수 없다')
  assert.equal(paidOfferOf({ ...paid, price_version: null }), null, '가격 버전 없이는 서버가 받지 않는다')
})

test('상품 정보가 없어도 안 산 유료 편은 잠겨 있다', () => {
  assert.equal(isPaidLocked({ is_paid: true, locked: true, product_id: null }), true, '자물쇠를 빼면 빈 칸처럼 보인다')
  assert.equal(isPaidLocked({ is_paid: true, locked: false }), false, '산 편은 그대로 보인다')
  assert.equal(isPaidLocked({ is_paid: false, locked: false }), false)
  assert.equal(isPaidLocked({}), false)
})

test('구매 실패를 화면이 할 일로 바꾼다', () => {
  assert.deepEqual(
    purchaseFailureOf(new ApiError('x', 402, 'INSUFFICIENT_CREDIT', { required: 30, available: 10 })),
    { kind: 'insufficient', required: 30, available: 10 },
  )
  assert.deepEqual(purchaseFailureOf(new ApiError('x', 403, 'IDENTITY_VERIFICATION_REQUIRED')), { kind: 'verify' })
  assert.deepEqual(purchaseFailureOf(new ApiError('x', 403, 'ADULT_REQUIRED')), { kind: 'minor' })
  assert.deepEqual(purchaseFailureOf(new ApiError('x', 409, 'PRICE_CHANGED')), { kind: 'priceChanged' })
  assert.deepEqual(purchaseFailureOf(new ApiError('x', 401)), { kind: 'login' })
  assert.equal(purchaseFailureOf(new Error('boom')).kind, 'other')
})

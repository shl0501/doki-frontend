import assert from 'node:assert/strict'
import test from 'node:test'
import { actionBadge, isGirlfriendLockedSheet, showsActionLock } from './callActionAccess.ts'

test('여자친구 전이면 시트 전체를 잠근다', () => {
  assert.equal(isGirlfriendLockedSheet('girlfriend_required', []), true)
  assert.equal(isGirlfriendLockedSheet('girlfriend_required', [{ lock_reason: null }]), true, '최상위 값이 정본')
  // 최상위 필드가 없는 응답이라도 항목이 모두 잠겼으면 같은 뜻.
  assert.equal(
    isGirlfriendLockedSheet(undefined, [{ lock_reason: 'girlfriend_required' }, { lock_reason: 'girlfriend_required' }]),
    true,
  )
  assert.equal(isGirlfriendLockedSheet(null, [{ lock_reason: 'girlfriend_required' }, { lock_reason: null }]), false)
  assert.equal(isGirlfriendLockedSheet(null, []), false, '빈 목록은 잠금이 아니라 준비 중')
  assert.equal(isGirlfriendLockedSheet(null, [{ lock_reason: 'purchase_required' }]), false)
})

test('여자친구에게 열린 애교·터치·매력 칸은 무료, 프라이빗은 가격·소장', () => {
  assert.deepEqual(actionBadge({ locked: false, lock_reason: null, credit_price: null, owned: true }, false), { kind: 'free' })
  assert.deepEqual(
    actionBadge({ locked: true, lock_reason: 'purchase_required', credit_price: 10, owned: false }, true),
    { kind: 'price', price: 10 },
  )
  assert.deepEqual(actionBadge({ locked: false, lock_reason: null, credit_price: 10, owned: true }, true), { kind: 'owned' })
  // 웹·해외 무료는 가격 0 — 무료로 바로 연다.
  assert.deepEqual(actionBadge({ locked: true, lock_reason: 'purchase_required', credit_price: 0, owned: false }, true), { kind: 'free' })
  assert.deepEqual(actionBadge({ locked: true, lock_reason: 'girlfriend_required', credit_price: null, owned: false }, false), { kind: 'free' })
})

test('자물쇠는 정말 잠긴 칸에만', () => {
  assert.equal(showsActionLock({ locked: false, lock_reason: null, credit_price: null }), false)
  assert.equal(showsActionLock({ locked: true, lock_reason: 'purchase_required', credit_price: 10 }), true)
  assert.equal(showsActionLock({ locked: true, lock_reason: 'purchase_required', credit_price: 0 }), false)
  assert.equal(showsActionLock({ locked: true, lock_reason: 'identity_verification_required', credit_price: null }), true)
  assert.equal(showsActionLock({ locked: true, lock_reason: 'girlfriend_required', credit_price: null }), true)
})

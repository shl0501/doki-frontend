import { test } from 'node:test'
import assert from 'node:assert/strict'
import { chatRoomAccess } from './chatAccess.ts'

test('여자친구 단계부터 채팅방에 들어간다', () => {
  assert.equal(chatRoomAccess(3, null), 'allowed')
  assert.equal(chatRoomAccess(undefined, 3), 'allowed')
  assert.equal(chatRoomAccess(1, 3), 'allowed')
  assert.equal(chatRoomAccess(0, null), 'locked')
  assert.equal(chatRoomAccess(2, 2), 'locked')
  assert.equal(chatRoomAccess(undefined, null), 'locked')
})

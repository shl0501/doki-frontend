import assert from 'node:assert/strict'
import test from 'node:test'
import { isOverlappingBackchannel } from './transcriptReview.ts'

test('standalone backchannels during character speech stay out of the transcript', () => {
  assert.equal(isOverlappingBackchannel('네.', true), true)
  assert.equal(isOverlappingBackchannel('응!', true), true)
  assert.equal(isOverlappingBackchannel('맞아', true), true)
})

test('normal replies and nonoverlapping answers keep automatic sending', () => {
  assert.equal(isOverlappingBackchannel('네', false), false)
  assert.equal(isOverlappingBackchannel('네, 그게 좋아요', true), false)
  assert.equal(isOverlappingBackchannel('잠깐, 그게 아니라', true), false)
})

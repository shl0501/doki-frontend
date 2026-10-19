import assert from 'node:assert/strict'
import test from 'node:test'
import { shouldReviewOverlappingReply } from './transcriptReview.ts'

test('character speech overlap sends ambiguous acknowledgements for confirmation', () => {
  assert.equal(shouldReviewOverlappingReply('네.', true), true)
  assert.equal(shouldReviewOverlappingReply('응!', true), true)
  assert.equal(shouldReviewOverlappingReply('맞아', true), true)
})

test('normal replies and nonoverlapping answers keep automatic sending', () => {
  assert.equal(shouldReviewOverlappingReply('네', false), false)
  assert.equal(shouldReviewOverlappingReply('네, 그게 좋아요', true), false)
  assert.equal(shouldReviewOverlappingReply('잠깐, 그게 아니라', true), false)
})

/**
 * During the character's speech these short replies can be either a backchannel
 * or an answer. The research lab could not distinguish them reliably from a
 * partial transcript, so let the user confirm instead of spending a call turn.
 */
const AMBIGUOUS_OVERLAP_REPLIES = new Set(['네', '응', '아하', '맞아'])

export function shouldReviewOverlappingReply(text: string, characterSpeakingAtStart: boolean): boolean {
  if (!characterSpeakingAtStart) return false
  const normalized = text.trim().replace(/[\s.,!?。！？~…]+$/gu, '').trim()
  return AMBIGUOUS_OVERLAP_REPLIES.has(normalized)
}

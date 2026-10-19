/**
 * During the character's speech these standalone replies are treated as
 * backchannels. A longer phrase remains visible and can become a user turn.
 */
const AMBIGUOUS_OVERLAP_REPLIES = new Set(['네', '응', '아하', '맞아'])

export function isOverlappingBackchannel(text: string, characterSpeakingAtStart: boolean): boolean {
  if (!characterSpeakingAtStart) return false
  const normalized = text.trim().replace(/[\s.,!?。！？~…]+$/gu, '').trim()
  return AMBIGUOUS_OVERLAP_REPLIES.has(normalized)
}

import type { StreamAffinity } from '../domain/conversationTurnState'

// Count user replies, including a submitted reply awaiting its assessment.
// The assessed turn also covers a restored call whose transcript is still loading.
export function isAffinityHidden(usedTurns: number, assessedTurn: number = 0): boolean {
  return Math.max(usedTurns, assessedTurn) >= 7
}

export function visibleAffinity(affinity: StreamAffinity | null, usedTurns: number): StreamAffinity | null {
  return isAffinityHidden(usedTurns, affinity?.lastTurn?.turnNo) ? null : affinity
}

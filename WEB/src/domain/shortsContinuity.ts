/** Append each server item once, including duplicates within the same response. */
export function appendUniqueShorts<T extends { id: number }>(current: readonly T[], incoming: readonly T[]): T[] {
  const seen = new Set(current.map(item => item.id))
  return [...current, ...incoming.filter(item => {
    if (seen.has(item.id)) return false
    seen.add(item.id)
    return true
  })]
}

/** Play from the tapped item; replay the whole feed only after the server is exhausted. */
export function shortsPlaybackPages<T extends { id: number }>(items: readonly T[], startId: number, cycles: number, hasMore: boolean): { uid: string; item: T }[] {
  const found = items.findIndex(item => item.id === startId)
  const first = items.slice(Math.max(found, 0)).map(item => ({ uid: `0-${item.id}`, item }))
  if (hasMore) return first
  return [...first, ...Array.from({ length: Math.max(0, cycles - 1) }, (_, cycle) =>
    items.map(item => ({ uid: `${cycle + 1}-${item.id}`, item }))).flat()]
}

export interface ShortsGridPosition {
  top: number
  itemId: number
  tileKey: string
  offset: number
  cycles: number
}

/** Preserve exact position if no swipe occurred; center the last viewed item otherwise. */
export function restoredGridTop(saved: ShortsGridPosition, viewedId: number, tileTop: number | null, tileHeight: number, viewportHeight: number): number {
  if (tileTop === null) return saved.top
  return Math.max(0, viewedId === saved.itemId
    ? tileTop - saved.offset
    : tileTop - (viewportHeight - tileHeight) / 2)
}

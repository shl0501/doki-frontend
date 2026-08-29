import { apiFetch } from './client'
import type { ExploreResponse } from './types'

/** iOS `ExploreAPI.swift` 대응. */
export const exploreApi = {
  /** GET /api/v1/explore */
  fetch: (limit = 20, cursor?: string | null, signal?: AbortSignal) =>
    apiFetch<ExploreResponse>('/api/v1/explore', {
      query: { limit, cursor },
      auth: 'optional',
      signal,
    }),

  /**
   * POST /api/v1/explore/{id}/swipe — 넘김 기록. 베스트에포트다.
   *
   * 어느 쪽으로 넘겼는지가 "거절이 몰리는 캐릭터"를 찾는 근거라 남기지만,
   * 실패해도 카드는 이미 넘어갔다. 던지지 않는다.
   */
  swipe: async (characterId: number, action: string): Promise<void> => {
    try {
      await apiFetch<void>(`/api/v1/explore/${characterId}/swipe`, {
        method: 'POST',
        body: { action },
        auth: 'required',
      })
    } catch {
      /* 기록 실패는 무시 */
    }
  },
}

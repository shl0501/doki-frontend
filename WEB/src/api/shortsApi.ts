import { apiFetch, apiToggle } from './client'
import type { ShortsListResponse } from './types'

/** iOS `ShortsAPI.swift` 대응. */
export const shortsApi = {
  /**
   * GET /api/v1/shorts
   *
   * `characterId` 는 서버에 아직 없는 필터다. 모르는 쿼리는 무시되므로 붙여도 해가 없고,
   * 생기는 날 서버만 고치면 된다. 그때까지는 호출부가 받은 목록을 한 번 더 거른다.
   */
  fetch: (
    options: { limit?: number; cursor?: string | null; characterId?: number } = {},
    signal?: AbortSignal,
  ) =>
    apiFetch<ShortsListResponse>('/api/v1/shorts', {
      query: {
        limit: options.limit ?? 30,
        cursor: options.cursor,
        character_id: options.characterId,
      },
      auth: 'optional',
      signal,
    }),

  /** POST/DELETE /api/v1/shorts/{id}/like */
  setLiked: (shortsId: number, liked: boolean) =>
    apiToggle(`/api/v1/shorts/${shortsId}/like`, liked ? 'POST' : 'DELETE'),
}

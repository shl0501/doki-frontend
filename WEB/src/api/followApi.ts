import { apiFetch } from './client'
import type { FollowListResponse, FollowRow } from './types'

/** iOS `FollowAPI.swift` 대응. 응답은 탐색 목록과 같은 `characters` 봉투다. */
export const followApi = {
  /** GET /api/v1/members/me/following */
  following: async (signal?: AbortSignal): Promise<FollowRow[]> => {
    const response = await apiFetch<FollowListResponse>('/api/v1/members/me/following', {
      auth: 'required',
      signal,
    })
    return response.characters ?? []
  },
}

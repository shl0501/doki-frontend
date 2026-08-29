import { apiFetch, apiToggle } from './client'
import type { CharacterProfileDetail } from './types'

/** iOS `CharacterProfileAPI.swift` + `FollowActionAPI.swift` 대응. */
export const characterApi = {
  /** GET /api/v1/characters/{id} */
  profile: (characterId: number, signal?: AbortSignal) =>
    apiFetch<CharacterProfileDetail>(`/api/v1/characters/${characterId}`, {
      auth: 'optional',
      signal,
    }),

  /** POST/DELETE /api/v1/characters/{id}/follow — MY 탭 '관심있는 캐릭터'가 이걸 읽는다. */
  setFollowed: (characterId: number, followed: boolean) =>
    apiToggle(`/api/v1/characters/${characterId}/follow`, followed ? 'POST' : 'DELETE'),
}

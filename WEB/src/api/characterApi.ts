import { apiFetch, apiToggle } from './client'
import { CHARACTER_PROFILE_TIMEOUT_MS } from '../config/constants'
import type { CharacterProfileDetail } from './types'

/** iOS `CharacterProfileAPI.swift` + `FollowActionAPI.swift` 대응. */
export const characterApi = {
  /**
   * GET /api/v1/characters/{id}
   *
   * **항상 새로 받는다**(iOS 32dd6c7 `reloadIgnoringLocalCacheData` + `Cache-Control: no-cache`).
   * 스테이지 카탈로그·관계 단계가 이 응답에 실리는데, 통화를 마친 직후 캐시된 옛 값을 읽으면
   * 방금 깬 단계가 잠긴 채로 보인다.
   */
  profile: (characterId: number, signal?: AbortSignal) =>
    apiFetch<CharacterProfileDetail>(`/api/v1/characters/${characterId}`, {
      auth: 'optional',
      signal,
      timeoutMs: CHARACTER_PROFILE_TIMEOUT_MS,
      cache: 'no-store',
      headers: { 'Cache-Control': 'no-cache' },
    }),

  /** POST/DELETE /api/v1/characters/{id}/follow — MY 탭 '관심있는 캐릭터'가 이걸 읽는다. */
  setFollowed: (characterId: number, followed: boolean) =>
    apiToggle(`/api/v1/characters/${characterId}/follow`, followed ? 'POST' : 'DELETE'),
}

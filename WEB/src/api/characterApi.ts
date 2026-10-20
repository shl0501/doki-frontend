import { apiFetch, apiToggle } from './client'
import { CHARACTER_PROFILE_TIMEOUT_MS } from '../config/constants'
import { contentLocaleFor } from '../i18n/contentLocale'
import { getLocale } from '../i18n/locale'
import type { CharacterProfileDetail, ChatPhotoUnlockResponse } from './types'

/** iOS `CharacterProfileAPI.swift` + `FollowActionAPI.swift` 대응. */
export const characterApi = {
  /**
   * GET /api/v1/characters/{id}
   *
   * **항상 새로 받는다**(iOS 32dd6c7 `reloadIgnoringLocalCacheData` + `Cache-Control: no-cache`).
   * 스테이지 카탈로그·관계 단계가 이 응답에 실리는데, 통화를 마친 직후 캐시된 옛 값을 읽으면
   * 방금 깬 단계가 잠긴 채로 보인다.
   */
  profile: (characterId: number, signal?: AbortSignal, locale = getLocale()) =>
    apiFetch<CharacterProfileDetail>(`/api/v1/characters/${characterId}`, {
      auth: 'optional',
      query: { locale: contentLocaleFor(locale) },
      signal,
      timeoutMs: CHARACTER_PROFILE_TIMEOUT_MS,
      cache: 'no-store',
      headers: { 'Cache-Control': 'no-cache' },
    }),

  /**
   * POST /api/v1/characters/{id}/photos/{photo_id}/unlock — 채팅 사진 한 장을 연다.
   * 화면이 본 가격을 그대로 싣는다. 웹은 무료라 0 이고, 하루 무료 횟수를 넘기면
   * 429 DAILY_FREE_UNLOCK_LIMIT_REACHED 가 온다. 같은 탭을 두 번 눌러도 한 번만 열리게 키를 단다.
   */
  unlockPhoto: (characterId: number, photoId: number, expectedCreditPrice: number, idempotencyKey: string) =>
    apiFetch<ChatPhotoUnlockResponse>(`/api/v1/characters/${characterId}/photos/${photoId}/unlock`, {
      method: 'POST',
      body: { expected_credit_price: expectedCreditPrice },
      auth: 'required',
      headers: { 'Idempotency-Key': idempotencyKey },
    }),

  /** POST/DELETE /api/v1/characters/{id}/follow — MY 탭 '관심있는 캐릭터'가 이걸 읽는다. */
  setFollowed: (characterId: number, followed: boolean) =>
    apiToggle(`/api/v1/characters/${characterId}/follow`, followed ? 'POST' : 'DELETE'),
}

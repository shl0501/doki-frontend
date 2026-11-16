import { apiFetch, apiToggle } from './client'
import { contentLocaleFor } from '../i18n/contentLocale'
import { getLocale } from '../i18n/locale'
import type { ShortsListResponse } from './types'

/** iOS `ShortsAPI.swift` 대응. */
export const shortsApi = {
  /**
   * GET /api/v1/shorts
   *
   * `characterId` 를 주면 그 캐릭터의 쇼츠만 온다(서버 필터). 없으면 전체 피드다.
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
        locale: contentLocaleFor(getLocale()),
      },
      auth: 'optional',
      signal,
    }).then((page) => ({ ...page, shorts: page.shorts.filter((item) => item.audience_rating !== 'ADULT') })),

  /** POST/DELETE /api/v1/shorts/{id}/like */
  setLiked: (shortsId: number, liked: boolean) =>
    apiToggle(`/api/v1/shorts/${shortsId}/like`, liked ? 'POST' : 'DELETE'),
}

import { apiFetch, apiToggle } from './client'
import { contentLocaleFor } from '../i18n/contentLocale'
import { getLocale } from '../i18n/locale'
import type { GalleryListResponse, GalleryPost } from './types'

/** iOS `GalleryAPI.swift` 대응. */
export const galleryApi = {
  /** GET /api/v1/characters/{id}/gallery */
  fetch: async (characterId: number, limit = 30, signal?: AbortSignal, locale = getLocale()): Promise<GalleryPost[]> => {
    const response = await apiFetch<GalleryListResponse>(
      `/api/v1/characters/${characterId}/gallery`,
      { query: { limit, locale: contentLocaleFor(locale) }, auth: 'optional', signal },
    )
    return response.items ?? []
  },

  /**
   * POST/DELETE /api/v1/gallery/{id}/like
   *
   * 화면에 수를 안 보여줘도 서버에는 남긴다 — '좋아요한 게시글' 모아보기의 근거다.
   */
  setLiked: (galleryId: number, liked: boolean) =>
    apiToggle(`/api/v1/gallery/${galleryId}/like`, liked ? 'POST' : 'DELETE'),
}

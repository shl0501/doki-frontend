import { apiFetch } from './client'
import type { LikedGalleryMedia, LikedShort } from './types'

/** iOS `LikesAPI.swift` 대응. 게시글 단위가 아니라 **미디어 단위**로 온다. */
export const likesApi = {
  /** GET /api/v1/members/me/likes/shorts */
  shorts: async (signal?: AbortSignal): Promise<LikedShort[]> => {
    const response = await apiFetch<{ items: LikedShort[] }>('/api/v1/members/me/likes/shorts', {
      auth: 'required',
      signal,
    })
    return response.items ?? []
  },

  /** GET /api/v1/members/me/likes/gallery */
  gallery: async (signal?: AbortSignal): Promise<LikedGalleryMedia[]> => {
    const response = await apiFetch<{ items: LikedGalleryMedia[] }>(
      '/api/v1/members/me/likes/gallery',
      { auth: 'required', signal },
    )
    return response.items ?? []
  },
}

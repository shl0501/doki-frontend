import type { GalleryPost } from '../api/types'
import { isVideoFile } from './mediaVariants'

/** 게시글에 담긴 미디어 한 장. 그리드와 뷰어가 같은 값을 본다. */
export interface GalleryItem {
  url: string
  isVideo: boolean
}

export function galleryItems(post: GalleryPost): GalleryItem[] {
  const urls = post.media_urls ?? []
  const types = post.media_types ?? []
  return urls.map((url, index) => ({
    url,
    isVideo: (index < types.length ? types[index] : 'image') === 'video',
  }))
}

/**
 * 그리드에 쓸 대표 미디어(첫 장). 축소본이 있으면 그걸 가리킨다.
 *
 * 축소본이 **그림**이면 영상 게시글이라도 `isVideo` 를 내려놓는다. 서버가 영상에도
 * thumb 을 만들어 주는데, 여기서 원본 종류만 보고 영상이라고 표시하면 화면이
 * 정지된 플레이어를 그려 검은 칸이 된다.
 */
export function galleryThumbnail(post: GalleryPost): GalleryItem | null {
  const items = galleryItems(post)
  const first = items[0]
  if (!first) return null
  const small = post.thumb_urls?.[0]
  if (!small) return first
  return { url: small, isVideo: first.isVideo && isVideoFile(small) }
}

/**
 * 여자친구만 볼 수 있는 글인가.
 *
 * 서버에 아직 이 필드가 없다. 모르는 값이 와도 전체 공개로 떨어뜨린다 —
 * 못 받았다고 비공개로 취급하면 멀쩡한 글이 통째로 잠긴 탭에 갇힌다.
 */
export function isGirlfriendOnly(post: GalleryPost): boolean {
  return post.visibility === 'girlfriend'
}

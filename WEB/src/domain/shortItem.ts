import type { ShortsFeedItem } from '../api/types'
import { parseDate } from './dates'
import { pickVariant } from './mediaVariants'

/**
 * 숏츠 한 편의 뷰모델. iOS `ShortItem` 대응(목업 전용 필드는 뺐다 — 웹에는 번들 영상이 없다).
 *
 * `hue` 는 영상이 없을 때만 쓰는 배경색이라 서버 항목은 id 로 적당히 흩어 준다.
 */
export interface ShortItem {
  id: number
  characterId: number | null
  characterName: string
  handle: string
  caption: string
  sound: string
  likes: number
  comments: number
  liked: boolean
  hue: number
  videoUrl: string | null
  thumbnailUrl: string | null
  photoUrl: string | null
  variants: Record<string, string>
  createdAt: Date | null
}

export function toShortItem(feed: ShortsFeedItem): ShortItem {
  return {
    id: feed.id,
    characterId: feed.character_id ?? null,
    characterName: feed.character_name ?? '',
    handle: feed.handle ?? '',
    caption: feed.caption ?? '',
    sound: feed.sound ?? '',
    likes: feed.like_count ?? 0,
    comments: feed.comment_count ?? 0,
    liked: feed.liked ?? false,
    hue: (feed.id % 10) / 10,
    videoUrl: feed.video_url,
    thumbnailUrl: feed.thumbnail_url,
    photoUrl: feed.profile_photo_url,
    variants: feed.variants ?? {},
    createdAt: parseDate(feed.created_at),
  }
}

/** 지금 회선에 맞는 재생 주소. */
export function shortPlaybackUrl(item: ShortItem): string | null {
  return pickVariant(item.variants, item.videoUrl)
}

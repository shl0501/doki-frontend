import type { ShortsFeedItem } from '../api/types'
import { parseDate } from './dates'
import { pickVariant } from './mediaVariants'
import { isPaidLocked, paidOfferOf, type PaidOffer } from './paidContent'

/**
 * 숏츠 한 편의 뷰모델. iOS `ShortItem` 대응(목업 전용 필드는 뺐다 — 웹에는 번들 영상이 없다).
 *
 * `hue` 는 영상이 없을 때만 쓰는 배경색이라 서버 항목은 id 로 적당히 흩어 준다.
 * `isPhoto` 인 항목은 `videoUrl` 이 곧 사진 주소다 — 재생기에 넣으면 검은 화면이 뜬다.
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
  /** media_type === "image" */
  isPhoto: boolean
  /** 가로/세로. 서버가 크기를 모르면 null(세로로 본다). */
  aspectRatio: number | null
  /** "ALL"(기본) | "ADULT" — 인증 전 웹에서는 흐림 + 성인인증 안내로 그린다. */
  audienceRating: string
  /** 아직 안 산 유료 편의 상품. 무료거나 이미 샀으면 null. 잠긴 편의 썸네일은 서버가 흐린 사본을 준다. */
  paidOffer: PaidOffer | null
  /**
   * 아직 안 산 유료 편인가(`is_paid && locked`). 상품을 못 받아 `paidOffer` 가 null 이어도 잠금은
   * 잠금이다 — 원본 주소가 없으니 자물쇠 막을 덮어야 한다.
   */
  paidLocked: boolean
}

export function toShortItem(feed: ShortsFeedItem): ShortItem {
  const width = feed.width ?? 0
  const height = feed.height ?? 0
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
    isPhoto: (feed.media_type ?? 'video') === 'image',
    aspectRatio: width > 0 && height > 0 ? width / height : null,
    audienceRating: feed.audience_rating ?? 'ALL',
    paidOffer: paidOfferOf(feed),
    paidLocked: isPaidLocked(feed),
  }
}

/** 지금 회선에 맞는 재생 주소(사진이면 사진 주소 — 변형 규칙은 같다). */
export function shortPlaybackUrl(item: ShortItem): string | null {
  return pickVariant(item.variants, item.videoUrl)
}

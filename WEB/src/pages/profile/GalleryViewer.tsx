import { useEffect, useMemo, useRef, useState } from 'react'
import { AutoPlayVideo } from '../../components/AutoPlayVideo'
import { HeartBurst } from '../../components/HeartBurst'
import { Icon } from '../../components/Icon'
import { BackCircleButton } from '../../components/ScreenHeader'
import { useActiveSnapItem } from '../../hooks/useActiveSnapItem'
import { useDoubleTap } from '../../hooks/useDoubleTap'
import { useDragScroll } from '../../hooks/useDragScroll'
import { galleryApi } from '../../api/galleryApi'
import type { GalleryPost } from '../../api/types'
import { galleryItems } from '../../domain/galleryPost'
import { useLocale } from '../../i18n/LocaleProvider'
import './GalleryViewer.css'

/**
 * 게시글 상세. iOS `GalleryViewer` 대응.
 *
 * **두 축이 다른 일을 한다**: 세로로 넘기면 다른 게시글, 가로로 넘기면 같은 게시글의
 * 다음 미디어. 한 게시글이 미디어 여러 장을 묶는 단위라, 가로를 게시글 이동에 쓰면
 * 두 축이 충돌한다.
 *
 * 영상은 **지금 보고 있는 한 장만** 재생한다 — 여러 개가 동시에 소리를 내거나
 * 지나간 게시글이 뒤에서 계속 도는 걸 막는다.
 */
interface GalleryViewerProps {
  posts: GalleryPost[]
  startIndex: number
  onClose: () => void
}

export function GalleryViewer({ posts, startIndex, onClose }: GalleryViewerProps) {
  const scroller = useRef<HTMLDivElement | null>(null)
  const viewerDrag = useDragScroll<HTMLDivElement>('y')
  const [likedIds, setLikedIds] = useState<Set<number>>(
    () => new Set(posts.filter((post) => post.liked).map((post) => post.id)),
  )
  const [burst, setBurst] = useState(0)
  // 썸네일을 눌렀을 뿐인데 소리가 나면 안 된다. 숏츠 플레이어와 같이 음소거로 시작한다.
  const [muted, setMuted] = useState(true)
  const [pausedByTap, setPausedByTap] = useState(false)
  /** 게시글별 가로 페이지. 화면을 벗어난 글은 첫 장으로 되돌린다. */
  const [pageByPost, setPageByPost] = useState<Record<number, number>>({})

  const { activeId, setActiveId, register } = useActiveSnapItem<number>(null, { threshold: 0.6 })

  // 시작 위치로 한 번 점프한다. 스냅 컨테이너라 scrollTop 을 직접 준다.
  useEffect(() => {
    const node = scroller.current
    if (!node || posts.length === 0) return
    node.scrollTop = node.clientHeight * Math.min(startIndex, posts.length - 1)
    setActiveId(posts[Math.min(startIndex, posts.length - 1)]?.id ?? null)
  }, [posts, startIndex, setActiveId])

  // 다른 게시글로 넘어가면 멈춤을 푼다 — 앞 글에서 멈춰 둔 것이 따라오면 안 된다.
  useEffect(() => {
    setPausedByTap(false)
  }, [activeId])

  useEffect(() => {
    const onKey = (event: KeyboardEvent) => {
      if (event.key === 'Escape') onClose()
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [onClose])

  const like = (post: GalleryPost) => {
    const wasLiked = likedIds.has(post.id)
    setLikedIds((prev) => {
      const copy = new Set(prev)
      if (wasLiked) copy.delete(post.id)
      else copy.add(post.id)
      return copy
    })
    if (!wasLiked) setBurst((value) => value + 1)

    void galleryApi.setLiked(post.id, !wasLiked).then((ok) => {
      if (ok) return
      setLikedIds((prev) => {
        const copy = new Set(prev)
        if (wasLiked) copy.add(post.id)
        else copy.delete(post.id)
        return copy
      })
    })
  }

  return (
    <div className="gallery-viewer" data-theme="dark">
      <div className="gallery-viewer__scroller" ref={scroller} {...viewerDrag}>
        {posts.map((post) => (
          <div key={post.id} className="gallery-viewer__page" ref={register(post.id)}>
            <PostPage
              post={post}
              isCurrent={post.id === activeId}
              page={pageByPost[post.id] ?? 0}
              onPageChange={(page) => setPageByPost((prev) => ({ ...prev, [post.id]: page }))}
              muted={muted}
              onToggleMute={() => setMuted((value) => !value)}
              pausedByTap={pausedByTap}
              onTogglePause={() => setPausedByTap((value) => !value)}
              isLiked={likedIds.has(post.id)}
              onLike={() => like(post)}
            />
          </div>
        ))}
      </div>

      {/* 나가는 자리는 숏츠 플레이어와 같은 좌상단 꺾쇠 — 같은 성격의 전체화면인데 자리가 다르면 눈이 헤맨다(iOS 0002111). */}
      <div className="gallery-viewer__back">
        <BackCircleButton onBack={onClose} />
      </div>

      <HeartBurst trigger={burst} />
    </div>
  )
}

/* ------------------------- 게시글 한 장 ------------------------- */

interface PostPageProps {
  post: GalleryPost
  isCurrent: boolean
  page: number
  onPageChange: (page: number) => void
  muted: boolean
  onToggleMute: () => void
  pausedByTap: boolean
  onTogglePause: () => void
  isLiked: boolean
  onLike: () => void
}

function PostPage({
  post,
  isCurrent,
  page,
  onPageChange,
  muted,
  onToggleMute,
  pausedByTap,
  onTogglePause,
  isLiked,
  onLike,
}: PostPageProps) {
  const { t } = useLocale()
  const items = useMemo(() => galleryItems(post), [post])
  const carousel = useRef<HTMLDivElement | null>(null)
  const current = items[page]

  const onTap = useDoubleTap(onLike, () => {
    if (current?.isVideo) onTogglePause()
  })

  /** 가로 캐러셀의 스냅 위치로 지금 몇 번째 장인지 읽는다. */
  const onScroll = () => {
    const node = carousel.current
    if (!node || node.clientWidth === 0) return
    const index = Math.round(node.scrollLeft / node.clientWidth)
    if (index !== page) onPageChange(index)
  }

  return (
    <div className="gallery-post">
      <div className="gallery-post__carousel" ref={carousel} onScroll={onScroll}>
        {items.map((item, index) => (
          <div key={item.url} className="gallery-post__slide">
            {item.isVideo ? (
              <AutoPlayVideo
                src={item.url}
                isPlaying={isCurrent && page === index}
                isPaused={pausedByTap}
                muted={muted}
                loop
                fit="contain"
              />
            ) : (
              <img src={item.url} alt={post.caption ?? ''} loading="lazy" />
            )}
          </div>
        ))}
      </div>

      <div className="gallery-post__surface" onPointerUp={onTap}>
        {pausedByTap && current?.isVideo && (
          <Icon name="play_arrow" size={54} filled className="gallery-post__play" />
        )}
      </div>

      {items.length > 1 && (
        <div className="gallery-post__dots">
          {items.map((item, index) => (
            <span key={item.url} className={index === page ? 'is-on' : ''} />
          ))}
        </div>
      )}

      {current?.isVideo && (
        <button
          type="button"
          className="gallery-post__mute icon-btn"
          aria-label={t(muted ? 'common.unmute' : 'common.mute')}
          onClick={onToggleMute}
        >
          <Icon name={muted ? 'volume_off' : 'volume_up'} size={16} filled bold />
        </button>
      )}

      {/* 글 없이 사진·영상만 보여 준다. 캡션과 하트를 얹던 검은 막대는 걷어 냈다 — 글이 빠진 자리에
          하트 하나만 얹힌 막대가 남으면 빈 상자처럼 보인다(iOS). */}
      <button
        type="button"
        className={`gallery-post__like${isLiked ? ' is-liked' : ''}`}
        aria-label={t(isLiked ? 'common.unlike' : 'common.like')}
        onClick={onLike}
      >
        <Icon name="favorite" size={24} filled={isLiked} bold />
      </button>
    </div>
  )
}

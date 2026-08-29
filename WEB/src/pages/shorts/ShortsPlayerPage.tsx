import { useEffect, useMemo, useRef, useState } from 'react'
import { useLocation, useSearchParams } from 'react-router-dom'
import { ShortPage } from './ShortPage'
import { BackCircleButton } from '../../components/ScreenHeader'
import { Icon } from '../../components/Icon'
import { useActiveSnapItem } from '../../hooks/useActiveSnapItem'
import { useInfiniteScroll } from '../../hooks/useInfiniteScroll'
import { resolveShortsStore } from '../../stores/shortsStore'
import './ShortsPlayerPage.css'

/**
 * 세로 스냅 플레이어. iOS `ShortsPlayerView` 대응.
 *
 * **자동재생 정책**: 브라우저는 사용자 제스처 없이 소리 나는 재생을 막는다. 그래서
 * 음소거로 시작하고, 처음 한 번은 "소리 켜기" 버튼을 크게 띄운다. iOS 는 이 제약이
 * 없어 소리부터 나지만, 없는 걸 있는 척하면 첫 편이 통째로 안 뜬다.
 *
 * **누른 편부터 아래로만** 담는다. 목록에서 5번째를 눌렀는데 위로 거슬러 올라갈 수
 * 있으면 "지금부터 이어서 본다"는 흐름이 깨진다.
 */
export default function ShortsPlayerPage() {
  const location = useLocation()
  const storeKey = (location.state as { storeKey?: string } | null)?.storeKey ?? null

  /*
   * 저장소는 훅이다. 훅의 정체가 렌더 중간에 바뀌면 React 의 훅 순서가 어긋난다 —
   * 그래서 storeKey 를 `key` 로 써서 **저장소가 바뀌면 화면을 새로 만든다.**
   * (프로필 영상 탭 → 전체 피드처럼 같은 경로에서 저장소만 갈리는 경우가 실제로 있다.)
   */
  return <ShortsPlayerInner key={storeKey ?? 'global'} storeKey={storeKey} />
}

function ShortsPlayerInner({ storeKey }: { storeKey: string | null }) {
  const [searchParams] = useSearchParams()
  const useStore = useMemo(() => resolveShortsStore(storeKey), [storeKey])

  const allItems = useStore((state) => state.items)
  const likedIds = useStore((state) => state.likedIds)
  const hasMore = useStore((state) => state.hasMore)
  const load = useStore((state) => state.load)
  const loadMore = useStore((state) => state.loadMore)
  const toggleLike = useStore((state) => state.toggleLike)

  const [isMuted, setIsMuted] = useState(true)
  const [showUnmuteHint, setShowUnmuteHint] = useState(true)
  const scroller = useRef<HTMLDivElement | null>(null)

  useEffect(() => {
    void load()
  }, [load])

  const startId = Number.parseInt(searchParams.get('start') ?? '', 10)

  const items = useMemo(() => {
    if (!Number.isFinite(startId)) return allItems
    const index = allItems.findIndex((item) => item.id === startId)
    return index >= 0 ? allItems.slice(index) : allItems
  }, [allItems, startId])

  /*
   * root 를 넘기지 않고 뷰포트를 쓴다. 스크롤러가 화면을 꽉 채우고 있고,
   * IntersectionObserver 는 조상의 overflow 클리핑까지 계산에 넣기 때문이다.
   * ref 를 root 로 주면 첫 렌더에 null 이라 관찰이 한 번 헛돈다.
   */
  const { activeId, setActiveId, register } = useActiveSnapItem<number>(null, { threshold: 0.6 })

  // 목록이 늦게 오면 첫 편이 없다가 생긴다. 그때 한 번 활성으로 잡아 준다.
  // 목록은 이미 시작 항목부터 잘려 있으므로 따로 스크롤할 필요가 없다.
  useEffect(() => {
    if (activeId === null && items.length > 0) setActiveId(items[0].id)
  }, [activeId, items, setActiveId])

  const sentinel = useInfiniteScroll(() => void loadMore(), {
    enabled: hasMore && storeKey === null,
    rootMargin: '200%',
  })

  const activeIndex = items.findIndex((item) => item.id === activeId)

  return (
    <div className="shorts-player">
      <div className="shorts-player__scroller" ref={scroller}>
        {items.map((item, index) => (
          <div key={item.id} className="shorts-player__page" ref={register(item.id)}>
            <ShortPage
              item={item}
              isActive={item.id === activeId}
              shouldPreload={activeIndex >= 0 && index === activeIndex + 1}
              isLiked={likedIds.has(item.id)}
              isMuted={isMuted}
              onLike={() => toggleLike(item.id)}
              onToggleMute={() => {
                setIsMuted((value) => !value)
                setShowUnmuteHint(false)
              }}
            />
          </div>
        ))}
        <div ref={sentinel} className="shorts-player__sentinel" />
      </div>

      <div className="shorts-player__top">
        <BackCircleButton />
      </div>

      {isMuted && showUnmuteHint && items.length > 0 && (
        <button
          type="button"
          className="shorts-player__unmute"
          onClick={() => {
            setIsMuted(false)
            setShowUnmuteHint(false)
          }}
        >
          <Icon name="volume_up" size={16} filled bold />
          소리 켜기
        </button>
      )}
    </div>
  )
}

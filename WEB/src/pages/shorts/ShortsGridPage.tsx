import { useEffect } from 'react'
import { useNavigate } from 'react-router-dom'
import { VideoThumbnail } from '../../components/VideoThumbnail'
import { useInfiniteScroll } from '../../hooks/useInfiniteScroll'
import { useGlobalShortsStore } from '../../stores/shortsStore'
import './ShortsGridPage.css'

/**
 * 숏츠 탭 첫 화면 — 칸이 모두 같은 3열 격자. iOS `ShortsView` 대응.
 *
 * **그리드는 썸네일만 그린다.** 영상을 열면 27편이 동시에 버퍼링을 시작해서
 * 정작 누른 영상이 밀린다. 다음 장은 끝에서 여섯 칸(두 줄) 앞의 sentinel 이 부른다 —
 * 바닥에 닿고 나서 받으면 스크롤이 한 번 멈춘다.
 */
export default function ShortsGridPage() {
  const navigate = useNavigate()
  const items = useGlobalShortsStore((state) => state.items)
  const isLoaded = useGlobalShortsStore((state) => state.isLoaded)
  const hasMore = useGlobalShortsStore((state) => state.hasMore)
  const load = useGlobalShortsStore((state) => state.load)
  const loadMore = useGlobalShortsStore((state) => state.loadMore)

  useEffect(() => {
    void load()
  }, [load])

  const sentinel = useInfiniteScroll(() => void loadMore(), { enabled: hasMore })

  return (
    <div className="shorts-grid" data-theme="dark">
      <div className="shorts-grid__list">
        {items.map((item) => (
          <button
            key={item.id}
            type="button"
            className="shorts-grid__tile pressable"
            onClick={() => navigate(`/shorts/player?start=${item.id}`)}
          >
            <VideoThumbnail
              thumbnailUrl={item.thumbnailUrl}
              videoUrl={item.thumbnailUrl ? null : item.videoUrl}
              hue={item.hue}
            />
          </button>
        ))}
      </div>

      {!isLoaded && <div className="spinner spinner--page" />}
      {isLoaded && items.length === 0 && (
        <p className="shorts-grid__empty">아직 올라온 숏츠가 없어요</p>
      )}

      {/* 끝에서 두 줄쯤 앞. 타일 크기가 화면마다 달라 픽셀 대신 요소로 잡는다. */}
      <div ref={sentinel} className="shorts-grid__sentinel" />
    </div>
  )
}

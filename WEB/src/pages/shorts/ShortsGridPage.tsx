import { useEffect, useMemo, useRef, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { Icon } from '../../components/Icon'
import { VideoThumbnail } from '../../components/VideoThumbnail'
import {
  SHORTS_GRID_COLUMNS,
  SHORTS_GRID_GAP_PX,
  SHORTS_GRID_TAIL_TILES,
  SHORTS_MAX_CYCLES,
} from '../../config/constants'
import { placeShortestColumn } from '../../domain/masonry'
import type { ShortItem } from '../../domain/shortItem'
import { useGlobalShortsStore } from '../../stores/shortsStore'
import './ShortsGridPage.css'

/**
 * 쇼츠 탭 첫 화면 — 3열 masonry 격자. iOS `ShortsView` 대응.
 *
 * 칸 높이는 원본 비율(서버 width/height)로 정한다(세로 영상은 0.82 배로 살짝 낮춘다). 칸 높이가
 * 저마다 달라 격자로는 줄이 안 맞으므로 열을 직접 나눠 **제일 짧은 열에 다음 칸**을 넣는다
 * (`domain/masonry.ts`). 칸은 1.5px 흰 줄만 두고 딱 붙인다 — 둥근 모서리·테두리·그림자는 실금처럼
 * 보여서 뺐다. 오른쪽 위 배지가 사진인지 영상인지 알린다.
 *
 * **바닥이 없다.** 끝에서 여섯 칸 앞에 닿으면 다음 장을 받고, 서버에 더 없으면 같은 목록을 한 바퀴
 * 더 붙인다(cycles). 그리디가 append-only 라 뒤에 붙여도 앞 배치가 안 바뀐다. 웹은 DOM 이 무한히
 * 자라면 안 되므로 바퀴 수에 상한을 둔다(README 웹 차이).
 *
 * **그리드는 썸네일만 그린다.** 영상을 열면 27편이 동시에 버퍼링을 시작해서 정작 누른 영상이 밀린다.
 */
interface LoopedTile {
  uid: string
  cycle: number
  item: ShortItem
}

export default function ShortsGridPage() {
  const navigate = useNavigate()
  const items = useGlobalShortsStore((state) => state.items)
  const isLoaded = useGlobalShortsStore((state) => state.isLoaded)
  const hasMore = useGlobalShortsStore((state) => state.hasMore)
  const load = useGlobalShortsStore((state) => state.load)
  const loadMore = useGlobalShortsStore((state) => state.loadMore)

  const [cycles, setCycles] = useState(1)
  const [cellWidth, setCellWidth] = useState(0)
  const root = useRef<HTMLDivElement | null>(null)
  const tailSentinel = useRef<HTMLElement | null>(null)

  useEffect(() => {
    void load()
  }, [load])

  // 나머지가 남으면 마지막 열과 오른쪽 끝 사이에 실금이 생긴다. 내림으로 폭을 맞춘다.
  useEffect(() => {
    const node = root.current
    if (!node) return
    const measure = () =>
      setCellWidth(Math.floor((node.clientWidth - SHORTS_GRID_GAP_PX * (SHORTS_GRID_COLUMNS - 1)) / SHORTS_GRID_COLUMNS))
    const observer = new ResizeObserver(measure)
    observer.observe(node)
    measure()
    return () => observer.disconnect()
  }, [])

  const tiles = useMemo<LoopedTile[]>(
    () =>
      Array.from({ length: cycles }, (_, cycle) => items.map((item) => ({ uid: `${cycle}-${item.id}`, cycle, item }))).flat(),
    [cycles, items],
  )

  const layout = useMemo(
    () =>
      cellWidth > 0
        ? placeShortestColumn(tiles, {
            cellWidth,
            columnCount: SHORTS_GRID_COLUMNS,
            gap: SHORTS_GRID_GAP_PX,
            ratioOf: (tile) => tile.item.aspectRatio,
          })
        : null,
    [cellWidth, tiles],
  )

  // 끝에서 여섯 칸 앞에 닿으면 다음 장을 받아 두고, 서버가 끝이면 한 바퀴 더 붙인다.
  const tailUid = tiles.length >= SHORTS_GRID_TAIL_TILES ? tiles[tiles.length - SHORTS_GRID_TAIL_TILES].uid : null
  useEffect(() => {
    const node = tailSentinel.current
    if (!node) return
    const observer = new IntersectionObserver((entries) => {
      if (!entries.some((entry) => entry.isIntersecting)) return
      if (hasMore) void loadMore()
      else if (items.length > 0) setCycles((value) => Math.min(value + 1, SHORTS_MAX_CYCLES))
    })
    observer.observe(node)
    return () => observer.disconnect()
  }, [hasMore, items.length, loadMore, tailUid])

  return (
    <div className="shorts-grid" data-theme="dark">
      {/* 폭이 0 이면 배치가 한 번 헛돈다 — 잰 뒤에 그린다. */}
      <div className="shorts-grid__columns" ref={root}>
        {layout &&
          layout.columns.map((column, columnIndex) => (
            <div key={columnIndex} className="shorts-grid__column">
              {column.map(({ item: tile, height }) => (
                <button
                  key={tile.uid}
                  ref={
                    tile.uid === tailUid
                      ? (node) => {
                          tailSentinel.current = node
                        }
                      : undefined
                  }
                  type="button"
                  className="shorts-grid__tile pressable"
                  style={{ width: cellWidth, height }}
                  onClick={() => navigate(`/shorts/player?start=${tile.item.id}`)}
                >
                  {tile.item.isPhoto ? (
                    // 사진 쇼츠는 그 사진이 곧 썸네일이다. png 를 영상으로 열 수는 없다.
                    <img className="shorts-grid__photo" src={tile.item.thumbnailUrl ?? tile.item.videoUrl ?? ''} alt="" loading="lazy" />
                  ) : (
                    <VideoThumbnail
                      thumbnailUrl={tile.item.thumbnailUrl}
                      videoUrl={tile.item.thumbnailUrl ? null : tile.item.videoUrl}
                      hue={tile.item.hue}
                    />
                  )}
                  {/* 사진인지 영상인지. 격자에서는 둘이 똑같이 정지 화면이라 눌러 보기 전에는 구분이 안 된다. */}
                  <span className="shorts-grid__badge">
                    <Icon name={tile.item.isPhoto ? 'photo' : 'play_arrow'} size={10} filled bold />
                  </span>
                </button>
              ))}
            </div>
          ))}
      </div>

      {!isLoaded && <div className="spinner spinner--page" />}
      {isLoaded && items.length === 0 && <p className="shorts-grid__empty">아직 올라온 숏츠가 없어요</p>}
    </div>
  )
}

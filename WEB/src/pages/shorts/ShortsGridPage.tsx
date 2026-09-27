import { useEffect, useMemo, useRef, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { AdultLockOverlay } from '../../components/AdultLockOverlay'
import { Icon } from '../../components/Icon'
import { VideoThumbnail } from '../../components/VideoThumbnail'
import { prefetchHead, prefetchImage } from '../../api/mediaPrefetch'
import { SHORTS_GRID_COLUMNS, SHORTS_GRID_GAP_PX } from '../../config/constants'
import { placeShortestColumn } from '../../domain/masonry'
import type { ShortItem } from '../../domain/shortItem'
import { shortPlaybackUrl } from '../../domain/shortItem'
import { useAdultLock } from '../../hooks/useAdultLock'
import { useAuthStore } from '../../stores/authStore'
import { useGlobalShortsStore } from '../../stores/shortsStore'
import { useLocale } from '../../i18n/LocaleProvider'
import './ShortsGridPage.css'

/**
 * 쇼츠 탭 첫 화면 — 3열 masonry 격자. iOS `ShortsView` 대응.
 *
 * 칸 높이는 원본 비율(서버 width/height)로 정한다(세로 영상은 0.82 배로 살짝 낮춘다). 칸 높이가
 * 저마다 달라 격자로는 줄이 안 맞으므로 열을 직접 나눠 **제일 짧은 열에 다음 칸**을 넣는다
 * (`domain/masonry.ts`). 칸은 1.5px 흰 줄만 두고 딱 붙인다 — 둥근 모서리·테두리·그림자는 실금처럼
 * 보여서 뺐다. 오른쪽 위 배지가 사진인지 영상인지 알린다.
 *
 * 실제 masonry 최하단에 닿으면 서버의 다음 장을 먼저 받는다. 서버 목록을 끝까지 받은 뒤에는
 * iOS 와 같이 현재 전체 목록을 처음부터 한 바퀴 더 붙인다. 같은 칸은 바퀴마다 별도 uid 를 가져
 * React 가 기존 칸으로 오인하지 않는다.
 *
 * **그리드는 썸네일만 그린다.** 영상을 열면 27편이 동시에 버퍼링을 시작해서 정작 누른 영상이 밀린다.
 */
interface LoopedTile {
  uid: string
  item: ShortItem
}

interface GridMetrics {
  cellWidth: number
  columnCount: number
  gap: number
  usesWebRatio: boolean
}

const GRID_SCROLL_KEY = 'shorts.gridScrollTop'
const GRID_FOCUS_KEY = 'shorts.gridFocusId'

export default function ShortsGridPage() {
  const navigate = useNavigate()
  const { t } = useLocale()
  const items = useGlobalShortsStore((state) => state.items)
  const isLoaded = useGlobalShortsStore((state) => state.isLoaded)
  const isLoading = useGlobalShortsStore((state) => state.isLoading)
  const loadError = useGlobalShortsStore((state) => state.loadError)
  const hasMore = useGlobalShortsStore((state) => state.hasMore)
  const load = useGlobalShortsStore((state) => state.load)
  const loadMore = useGlobalShortsStore((state) => state.loadMore)
  const reload = useGlobalShortsStore((state) => state.reload)
  const authStatus = useAuthStore((state) => state.status)
  const memberId = useAuthStore((state) => state.member?.id ?? null)
  const { isAdultLocked, requestAdultVerification } = useAdultLock()

  const [cycles, setCycles] = useState(1)
  const [metrics, setMetrics] = useState<GridMetrics>({
    cellWidth: 0,
    columnCount: SHORTS_GRID_COLUMNS,
    gap: SHORTS_GRID_GAP_PX,
    usesWebRatio: false,
  })
  const root = useRef<HTMLDivElement | null>(null)
  const tailSentinel = useRef<HTMLDivElement | null>(null)
  const isExtendingGrid = useRef(false)
  const didRestorePosition = useRef(false)

  const audienceKey = authStatus === 'member' ? `member:${memberId ?? 'unknown'}` : authStatus
  const loadedAudience = useRef<string | null>(null)

  useEffect(() => {
    if (authStatus === 'booting') return
    // 이 저장소는 탭을 오가도 살아 있다. 로그인 전 제한 응답을 회원 로그인 뒤
    // 그대로 쓰지 않도록 인증 주체가 확정될 때마다 첫 장을 새로 받는다.
    if (loadedAudience.current !== audienceKey) {
      loadedAudience.current = audienceKey
      setCycles(1)
      void reload()
      return
    }
    void load()
  }, [audienceKey, authStatus, load, reload])

  // 모바일은 iOS와 같은 3열 masonry, 웹은 한 화면에 더 많이 보이는 4~5열 9:16 카드다.
  useEffect(() => {
    const node = root.current
    if (!node) return
    const measure = () => {
      const usesWebRatio = node.clientWidth >= 680
      const columnCount = node.clientWidth >= 900 ? 5 : usesWebRatio ? 4 : SHORTS_GRID_COLUMNS
      const gap = usesWebRatio ? 3 : SHORTS_GRID_GAP_PX
      const cellWidth = Math.floor((node.clientWidth - gap * (columnCount - 1)) / columnCount)
      setMetrics({ cellWidth, columnCount, gap, usesWebRatio })
    }
    const observer = new ResizeObserver(measure)
    observer.observe(node)
    measure()
    return () => observer.disconnect()
  }, [])

  const tiles = useMemo<LoopedTile[]>(
    () =>
      Array.from({ length: cycles }, (_, cycle) =>
        items.map((item) => ({ uid: `${cycle}-${item.id}`, item })),
      ).flat(),
    [cycles, items],
  )

  const layout = useMemo(
    () =>
      metrics.cellWidth > 0
        ? placeShortestColumn(tiles, {
            cellWidth: metrics.cellWidth,
            columnCount: metrics.columnCount,
            gap: metrics.gap,
            // 데스크톱 목록은 원본 영상 크기와 무관하게 쇼츠 표준 세로 비율로 정돈한다.
            heightScale: metrics.usesWebRatio ? 1 : undefined,
            ratioOf: (tile) => metrics.usesWebRatio ? 9 / 16 : tile.item.aspectRatio,
          })
        : null,
    [metrics, tiles],
  )

  const warmItem = (item: ShortItem) => {
    const url = shortPlaybackUrl(item)
    if (item.isPhoto) prefetchImage(url)
    else prefetchHead(url)
  }

  const openItem = (item: ShortItem) => {
    const scrollRoot = root.current?.closest<HTMLElement>('.app-screen')
    if (scrollRoot) window.sessionStorage.setItem(GRID_SCROLL_KEY, String(scrollRoot.scrollTop))
    window.sessionStorage.setItem(GRID_FOCUS_KEY, String(item.id))
    warmItem(item)
    navigate(`/shorts/player?start=${item.id}`)
  }

  // 플레이어에서 뒤로 오면 보고 있던 목록 위치로 돌아간다. 라우트 전환 중
  // app-screen이 fixed overflow로 바뀌며 브라우저가 scrollTop을 잃는 경우까지 복구한다.
  useEffect(() => {
    if (didRestorePosition.current || !layout || tiles.length === 0) return
    const scrollRoot = root.current?.closest<HTMLElement>('.app-screen')
    if (!scrollRoot) return
    didRestorePosition.current = true
    const storedTop = Number.parseFloat(window.sessionStorage.getItem(GRID_SCROLL_KEY) ?? '')
    const focusedId = window.sessionStorage.getItem(GRID_FOCUS_KEY)
    window.requestAnimationFrame(() => {
      const focusedTile = focusedId
        ? root.current?.querySelector<HTMLElement>(`[data-short-id="${focusedId}"]`)
        : null
      // 플레이어에서 여러 편 넘겨 봤다면 마지막으로 본 편을 우선한다.
      // 아직 목록에 없는 ID일 때만 기존 스크롤 좌표로 물러선다.
      if (focusedTile) focusedTile.scrollIntoView({ block: 'center' })
      else if (Number.isFinite(storedTop)) scrollRoot.scrollTop = storedTop
    })
  }, [layout, tiles.length])

  // masonry 전체의 실제 바닥에 닿으면 다음 장을 받는다. 서버의 마지막 장까지 받은
  // 뒤에만 첫 쇼츠부터 다시 이어 붙인다(iOS `extendGridIfNearEnd`와 같은 순서).
  useEffect(() => {
    const node = tailSentinel.current
    const tileCount = tiles.length
    // 새 페이지가 붙을 때 감지기를 다시 걸어, 화면보다 목록이 짧아 감지점이 계속
    // 보이는 경우에도 다음 커서 또는 다음 반복 바퀴를 이어 붙인다.
    if (!node || tileCount === 0) return
    const observer = new IntersectionObserver((entries) => {
      if (!entries.some((entry) => entry.isIntersecting) || isExtendingGrid.current) return
      isExtendingGrid.current = true
      if (hasMore) {
        void loadMore().finally(() => {
          isExtendingGrid.current = false
        })
      } else {
        setCycles((value) => value + 1)
        isExtendingGrid.current = false
      }
    })
    observer.observe(node)
    return () => observer.disconnect()
  }, [hasMore, loadMore, tiles.length])

  return (
    <div className="shorts-grid">
      <header className="shorts-grid__header">
        <div>
          <span>SHORTS</span>
          <h1>{t('지금 올라온 쇼츠')}</h1>
        </div>
        <p>{t('캐릭터들의 새로운 순간을 만나보세요.')}</p>
      </header>

      {/* 폭이 0 이면 배치가 한 번 헛돈다 — 잰 뒤에 그린다. */}
      <div className="shorts-grid__columns" ref={root} style={{ gap: metrics.gap }}>
        {layout &&
          layout.columns.map((column, columnIndex) => (
            <div key={columnIndex} className="shorts-grid__column" style={{ gap: metrics.gap }}>
              {column.map(({ item: tile, height }) => {
                const locked = isAdultLocked(tile.item.audienceRating)
                return (
                <button
                  key={tile.uid}
                  type="button"
                  data-short-id={tile.item.id}
                  className="shorts-grid__tile pressable"
                  aria-label={`${tile.item.characterName} · ${tile.item.caption.trim() || t('숏츠')}${locked ? ` · ${t('본인인증')}` : ''}`}
                  style={{ width: metrics.cellWidth, height }}
                  onPointerEnter={() => { if (!locked) warmItem(tile.item) }}
                  onPointerDown={() => { if (!locked) warmItem(tile.item) }}
                  onFocus={() => { if (!locked) warmItem(tile.item) }}
                  // 잠긴 편은 재생기 대신 성인인증으로 — 재생은 서버도 막는다.
                  onClick={() => (locked ? requestAdultVerification() : openItem(tile.item))}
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
                  {!locked && (
                    <span className="shorts-grid__badge">
                      <Icon name={tile.item.isPhoto ? 'photo' : 'play_arrow'} size={10} filled bold />
                    </span>
                  )}
                  {locked && <AdultLockOverlay compact />}
                </button>
                )
              })}
            </div>
          ))}
      </div>

      {/* 데이터 순서상의 마지막 카드는 masonry에서 실제 최하단이 아닐 수 있다.
          다음 장을 기다릴 때는 이 자리가 iOS의 당겨진 바닥처럼 열리며 진행 상태를 보여 준다. */}
      <div
        ref={tailSentinel}
        className={`shorts-grid__sentinel${isLoaded && items.length > 0 && isLoading ? ' shorts-grid__sentinel--loading' : ''}`}
        aria-live="polite"
      >
        {isLoaded && items.length > 0 && isLoading && (
          <>
            <div className="spinner" aria-hidden="true" />
            <span>{t('쇼츠를 불러오는 중')}</span>
          </>
        )}
        {isLoaded && items.length > 0 && !isLoading && hasMore && loadError && (
          <button type="button" onClick={() => void loadMore()}>{t('다시 불러오기')}</button>
        )}
      </div>

      {isLoaded && items.length > 0 && isLoading && (
        <div className="shorts-grid__loading-more" role="status">
          <div className="spinner" aria-hidden="true" />
          <span>{t('쇼츠를 불러오는 중')}</span>
        </div>
      )}

      {!isLoaded && <div className="spinner spinner--page" />}
      {isLoaded && items.length === 0 && loadError && (
        <div className="shorts-grid__empty" role="alert">
          <p>{loadError}</p>
          <button type="button" onClick={() => { setCycles(1); void reload() }}>{t('다시 시도')}</button>
        </div>
      )}
      {isLoaded && items.length === 0 && !loadError && <p className="shorts-grid__empty">{t('아직 올라온 숏츠가 없어요')}</p>}
    </div>
  )
}

import { useEffect, useMemo, useRef, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { AdultLockOverlay } from '../../components/AdultLockOverlay'
import { PaidLockOverlay } from '../../components/PaidLockOverlay'
import { Icon } from '../../components/Icon'
import { VideoThumbnail } from '../../components/VideoThumbnail'
import { prefetchHead, prefetchImage } from '../../api/mediaPrefetch'
import { SHORTS_GRID_COLUMNS, SHORTS_GRID_GAP_PX } from '../../config/constants'
import { restoredGridTop } from '../../domain/shortsContinuity'
import { placeShortestColumn } from '../../domain/masonry'
import type { ShortItem } from '../../domain/shortItem'
import { shortPlaybackUrl } from '../../domain/shortItem'
import { useAdultLock } from '../../hooks/useAdultLock'
import { useAuthStore } from '../../stores/authStore'
import { useGlobalShortsStore } from '../../stores/shortsStore'
import { useLocale } from '../../i18n/LocaleProvider'
import './ShortsGridPage.css'

/**
 * 쇼츠 탭 첫 화면 — 칸이 모두 같은 9:16 격자. iOS `ShortsView`·안드로이드 `ShortsGridScreen` 대응.
 *
 * 원본 비율과 무관하게 모든 칸은 같은 9:16 크기다(iOS `cellHeight`, 안드로이드 `aspectRatio(9f / 16f)`).
 * 예전 웹은 원본 비율 masonry 라 폰에서 칸 높이가 들쭉날쭉해 앱과 다르게 보였다. 배치는 여전히
 * `domain/masonry.ts` 를 쓰지만 칸 높이가 모두 같아 iOS `index % columnCount` 와 같은 순서가 된다.
 * 칸은 1.5px 흰 줄만 두고 딱 붙인다 — 둥근 모서리·테두리·그림자는 실금처럼 보여서 뺐다.
 * 오른쪽 위 배지가 사진인지 영상인지 알린다(유료 편에도 단다 — 앱과 같다).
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
}

export default function ShortsGridPage() {
  const navigate = useNavigate()
  const { locale, t } = useLocale()
  const items = useGlobalShortsStore((state) => state.items)
  const isLoaded = useGlobalShortsStore((state) => state.isLoaded)
  const isLoading = useGlobalShortsStore((state) => state.isLoading)
  const loadError = useGlobalShortsStore((state) => state.loadError)
  const hasMore = useGlobalShortsStore((state) => state.hasMore)
  const ensureAudience = useGlobalShortsStore((state) => state.ensureAudience)
  const storeAudience = useGlobalShortsStore((state) => state.audienceKey)
  const loadMore = useGlobalShortsStore((state) => state.loadMore)
  const reload = useGlobalShortsStore((state) => state.reload)
  const authStatus = useAuthStore((state) => state.status)
  const memberId = useAuthStore((state) => state.member?.id ?? null)
  const { isAdultLocked, requestAdultVerification } = useAdultLock()

  const [cycles, setCycles] = useState(() => useGlobalShortsStore.getState().gridPosition?.cycles ?? 1)
  const [metrics, setMetrics] = useState<GridMetrics>({
    cellWidth: 0,
    columnCount: SHORTS_GRID_COLUMNS,
    gap: SHORTS_GRID_GAP_PX,
  })
  const root = useRef<HTMLDivElement | null>(null)
  const tailSentinel = useRef<HTMLDivElement | null>(null)
  const isExtendingGrid = useRef(false)
  const didRestorePosition = useRef(false)

  const audienceKey = `${authStatus === 'member' ? `member:${memberId ?? 'unknown'}` : authStatus}:${locale}`
  useEffect(() => {
    if (authStatus === 'booting') return
    if (useGlobalShortsStore.getState().audienceKey !== audienceKey) {
      setCycles(1)
      didRestorePosition.current = false
    }
    void ensureAudience(audienceKey)
  }, [audienceKey, authStatus, ensureAudience])

  // 모바일은 앱과 같은 3열, 웹은 한 화면에 더 많이 보이는 4~5열. 칸은 어느 쪽이든 9:16 이다.
  useEffect(() => {
    const node = root.current
    if (!node) return
    const measure = () => {
      const isWide = node.clientWidth >= 680
      const columnCount = node.clientWidth >= 900 ? 5 : isWide ? 4 : SHORTS_GRID_COLUMNS
      const gap = isWide ? 3 : SHORTS_GRID_GAP_PX
      const cellWidth = Math.floor((node.clientWidth - gap * (columnCount - 1)) / columnCount)
      setMetrics({ cellWidth, columnCount, gap })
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
            // 원본 영상 크기와 무관하게 쇼츠 표준 세로 비율로 정돈한다 — 폰에서도 앱과 같은 9:16.
            heightScale: 1,
            ratioOf: () => 9 / 16,
          })
        : null,
    [metrics, tiles],
  )

  const warmItem = (item: ShortItem) => {
    const url = shortPlaybackUrl(item)
    if (item.isPhoto) prefetchImage(url)
    else prefetchHead(url)
  }

  const openItem = (tile: LoopedTile, button: HTMLButtonElement) => {
    const scrollRoot = root.current?.closest<HTMLElement>('.app-screen')
    if (scrollRoot) useGlobalShortsStore.getState().saveGridPosition({
      top: scrollRoot.scrollTop, itemId: tile.item.id, tileKey: tile.uid, cycles,
      offset: button.getBoundingClientRect().top - scrollRoot.getBoundingClientRect().top,
    })
    warmItem(tile.item)
    navigate(`/shorts/player?start=${tile.item.id}`)
  }

  useEffect(() => {
    if (didRestorePosition.current || !layout || !isLoaded || isLoading || storeAudience !== audienceKey || tiles.length === 0) return
    const scrollRoot = root.current?.closest<HTMLElement>('.app-screen')
    if (!scrollRoot) return
    const frame = window.requestAnimationFrame(() => {
      const { gridPosition: saved, lastViewedId } = useGlobalShortsStore.getState()
      if (saved) {
        const viewedId = lastViewedId ?? saved.itemId
        const cycle = saved.tileKey.split('-')[0]
        const focused = root.current?.querySelector<HTMLElement>(`[data-short-key="${cycle}-${viewedId}"]`)
          ?? root.current?.querySelector<HTMLElement>(`[data-short-id="${viewedId}"]`)
        const tileTop = focused ? focused.getBoundingClientRect().top - scrollRoot.getBoundingClientRect().top + scrollRoot.scrollTop : null
        scrollRoot.scrollTop = restoredGridTop(saved, viewedId, tileTop, focused?.offsetHeight ?? 0, scrollRoot.clientHeight)
      }
      didRestorePosition.current = true
    })
    return () => window.cancelAnimationFrame(frame)
  }, [layout, tiles.length, isLoaded, isLoading, storeAudience, audienceKey])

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
          <h1>{t('shorts.gridTitle')}</h1>
        </div>
        <p>{t('shorts.gridBody')}</p>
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
                  data-short-key={tile.uid}
                  className="shorts-grid__tile pressable"
                  aria-label={`${tile.item.characterName} · ${tile.item.caption.trim() || t('common.shorts')}${locked ? ` · ${t('identity.title')}` : tile.item.paidLocked ? ` · ${t('paid.onlyForYou')}` : ''}`}
                  style={{ width: metrics.cellWidth, height }}
                  onPointerEnter={() => { if (!locked) warmItem(tile.item) }}
                  onPointerDown={() => { if (!locked) warmItem(tile.item) }}
                  onFocus={() => { if (!locked) warmItem(tile.item) }}
                  // 잠긴 편은 재생기 대신 성인인증으로 — 재생은 서버도 막는다.
                  onClick={(event) => (locked ? requestAdultVerification() : openItem(tile, event.currentTarget))}
                >
                  {tile.item.isPhoto ? (
                    // 사진 쇼츠는 그 사진이 곧 썸네일이다. png 를 영상으로 열 수는 없다.
                    <img className="shorts-grid__photo" src={tile.item.thumbnailUrl ?? tile.item.videoUrl ?? ''} alt="" loading="lazy" />
                  ) : (
                    <VideoThumbnail
                      thumbnailUrl={tile.item.thumbnailUrl}
                      // 잠긴 유료 편은 영상 첫 프레임으로 떨어지지 않는다(서버도 주소를 안 주지만 한 번 더).
                      videoUrl={tile.item.thumbnailUrl || tile.item.paidLocked ? null : tile.item.videoUrl}
                      hue={tile.item.hue}
                    />
                  )}
                  {/* 아직 안 산 유료 편 — 모자이크 위 자물쇠·"너에게만"·가격. 누르면 플레이어에서 구매 안내가 뜬다. */}
                  {!locked && tile.item.paidLocked && <PaidLockOverlay price={tile.item.paidOffer?.price} compact />}
                  {/* 사진인지 영상인지. 격자에서는 둘이 똑같이 정지 화면이라 눌러 보기 전에는 구분이 안 된다. */}
                  {!locked && !tile.item.paidLocked && (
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
            <span>{t('shorts.loadingShort')}</span>
          </>
        )}
        {isLoaded && items.length > 0 && !isLoading && hasMore && loadError && (
          <button type="button" onClick={() => void loadMore()}>{t('common.reload')}</button>
        )}
      </div>

      {isLoaded && items.length > 0 && isLoading && (
        <div className="shorts-grid__loading-more" role="status">
          <div className="spinner" aria-hidden="true" />
          <span>{t('shorts.loadingShort')}</span>
        </div>
      )}

      {!isLoaded && <div className="spinner spinner--page" />}
      {isLoaded && items.length === 0 && loadError && (
        <div className="shorts-grid__empty" role="alert">
          <p>{loadError}</p>
          <button type="button" onClick={() => { setCycles(1); void reload() }}>{t('common.retry')}</button>
        </div>
      )}
      {isLoaded && items.length === 0 && !loadError && <p className="shorts-grid__empty">{t('shorts.empty')}</p>}
    </div>
  )
}

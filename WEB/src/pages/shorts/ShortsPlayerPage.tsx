import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react'
import { useLocation, useNavigate, useSearchParams } from 'react-router-dom'
import { useStore } from 'zustand'
import { ShortPage } from './ShortPage'
import { GuestGate } from '../../components/GuestGate'
import { BackCircleButton } from '../../components/ScreenHeader'
import { prefetchHead, prefetchImage } from '../../api/mediaPrefetch'
import {
  SHORTS_MAX_CYCLES,
  SHORTS_PLAYER_TAIL_PAGES,
  SHORTS_PREFETCH_DELAY_MS,
  SHORTS_RENDER_WINDOW,
} from '../../config/constants'
import { guestShortsGate } from '../../domain/guestGates'
import { useGuestShortsLimit } from '../../stores/remoteConfigStore'
import { prefetchDepth } from '../../domain/mediaVariants'
import { shortsPlaybackPages } from '../../domain/shortsContinuity'
import { shortPlaybackUrl } from '../../domain/shortItem'
import { useActiveSnapItem } from '../../hooks/useActiveSnapItem'
import { useDragScroll } from '../../hooks/useDragScroll'
import { useAuthStore } from '../../stores/authStore'
import { resolveShortsStore } from '../../stores/shortsStore'
import { useLocale } from '../../i18n/LocaleProvider'
import './ShortsPlayerPage.css'

/**
 * 세로 스냅 플레이어. iOS `ShortsPlayerView` 대응.
 *
 * **자동재생 정책**: 브라우저는 사용자 제스처 없이 소리 나는 재생을 막는다. 그래서
 * 음소거로 시작한다(iOS 는 이 제약이 없어 소리부터 난다). 소리는 iOS 와 같은 자리의
 * 레일 음소거 토글로 켠다.
 *
 * **누른 편부터 아래로만** 담는다. 목록에서 5번째를 눌렀는데 위로 거슬러 올라갈 수
 * 있으면 "지금부터 이어서 본다"는 흐름이 깨진다.
 *
 * **서버의 다음 편을 먼저 받는다.** 끝에서 두 편 안으로 들어오면 다음 페이지를 받고,
 * 서버 목록을 모두 본 뒤 전체 목록을 반복한다(cycles, uid `${cycle}-${id}`). 활성 페이지 ±2 만
 * 실제로 그리고(나머지는 같은 높이의 빈 칸) 바퀴 수에 상한을 둔다(README 웹 차이).
 *
 * **게스트는 펼쳐 본 편을 센다.** 네 번째 편에서 벽이 선다(iOS GuestShortsGate).
 */
export default function ShortsPlayerPage() {
  const location = useLocation()
  const storeKey = (location.state as { storeKey?: string } | null)?.storeKey ?? null

  /*
   * 저장소는 훅이다. 훅의 정체가 렌더 중간에 바뀌면 React 의 훅 순서가 어긋난다 —
   * 그래서 storeKey 를 `key` 로 써서 **저장소가 바뀌면 화면을 새로 만든다.**
   */
  return <ShortsPlayerInner key={`${storeKey ?? 'global'}:${location.key}`} storeKey={storeKey} entryKey={location.key} />
}

function ShortsPlayerInner({ storeKey, entryKey }: { storeKey: string | null; entryKey: string }) {
  const { locale, t } = useLocale()
  const [searchParams] = useSearchParams()
  const navigate = useNavigate()
  const shortsStore = useMemo(() => resolveShortsStore(storeKey), [storeKey])

  const allItems = useStore(shortsStore, (state) => state.items)
  const isLoaded = useStore(shortsStore, (state) => state.isLoaded)
  const isLoading = useStore(shortsStore, (state) => state.isLoading)
  const ensureAudience = useStore(shortsStore, (state) => state.ensureAudience)
  const loadError = useStore(shortsStore, (state) => state.loadError)
  const likedIds = useStore(shortsStore, (state) => state.likedIds)
  const hasMore = useStore(shortsStore, (state) => state.hasMore)
  const load = useStore(shortsStore, (state) => state.load)
  const loadMore = useStore(shortsStore, (state) => state.loadMore)
  const reload = useStore(shortsStore, (state) => state.reload)
  const refreshItem = useStore(shortsStore, (state) => state.refreshItem)
  const removeCharacter = useStore(shortsStore, (state) => state.removeCharacter)
  const toggleLike = useStore(shortsStore, (state) => state.toggleLike)
  const authStatus = useAuthStore((state) => state.status)
  const memberId = useAuthStore((state) => state.member?.id ?? null)
  const isGuest = authStatus === 'guest'
  // 게스트 숏츠 한도는 원격 설정 `guest.shorts_limit`(폴백 3).
  const guestShortsLimit = useGuestShortsLimit()
  const [savedPlayback] = useState(() => {
    const saved = shortsStore.getState().playbackPosition
    return saved?.entryKey === entryKey ? saved : null
  })
  const didRestorePlayback = useRef(false)

  const [isMuted, setIsMuted] = useState(true)
  const [cycles, setCycles] = useState(savedPlayback?.cycles ?? 1)
  const [guestWall, setGuestWall] = useState(false)
  const scroller = useRef<HTMLDivElement | null>(null)
  const playerDrag = useDragScroll<HTMLDivElement>('y')
  const prefetchTimer = useRef<number | null>(null)

  useEffect(() => {
    if (authStatus === 'booting') return
    if (storeKey === null) void ensureAudience(`${authStatus === 'member' ? `member:${memberId ?? 'unknown'}` : authStatus}:${locale}`)
    else void load()
  }, [authStatus, memberId, ensureAudience, load, storeKey, locale])

  useEffect(() => {
    if (!isGuest) setGuestWall(false)
  }, [isGuest])

  const startId = Number.parseInt(searchParams.get('start') ?? '', 10)

  const pages = useMemo(
    () => shortsPlaybackPages(allItems, startId, cycles, hasMore),
    [allItems, startId, cycles, hasMore],
  )

  // 목록에서 들어오면 첫 렌더부터 누른 편을 활성화한다. null로 시작하면
  // IntersectionObserver가 한 번 돈 뒤에야 video.play()가 호출돼 검은 화면이 길어졌다.
  const { activeId, setActiveId, register } = useActiveSnapItem<string>(savedPlayback?.activeUid ?? pages[0]?.uid ?? null, { threshold: 0.6 })

  useEffect(() => {
    if (pages.length > 0 && (activeId === null || !pages.some(page => page.uid === activeId))) setActiveId(pages[0].uid)
  }, [activeId, pages, setActiveId])

  useLayoutEffect(() => {
    if (didRestorePlayback.current || pages.length === 0) return
    const node = scroller.current
    if (!node) return
    const target = savedPlayback ? pages.findIndex(page => page.uid === savedPlayback.activeUid) : 0
    if (target >= 0) node.scrollTop = target * node.clientHeight
    didRestorePlayback.current = true
  }, [pages, savedPlayback])

  const activeIndex = pages.findIndex((page) => page.uid === activeId)

  /* ------------------ 활성 편이 바뀔 때: 순환 연장 · 예열 · 게스트 셈 ------------------ */

  useEffect(() => {
    if (activeIndex < 0) return
    // 다음 서버 페이지가 없을 때만 전체 목록을 한 바퀴 더 붙인다.
    if (allItems.length > 0 && activeIndex >= pages.length - SHORTS_PLAYER_TAIL_PAGES) {
      if (hasMore) {
        if (!isLoading && !loadError) void loadMore()
      } else {
        setCycles((value) => Math.min(value + 1, SHORTS_MAX_CYCLES))
      }
    }

    // **지금 보는 영상이 먼저다.** 2초 기다렸다가 다음 편(회선 좋으면 2, 아니면 1)을 예열한다.
    // 사진도 같은 창에서 미리 받는다(iOS 13305c4) — 빠져 있으면 영상보다 작은 사진이 오히려 더 늦게 뜬다.
    if (prefetchTimer.current !== null) window.clearTimeout(prefetchTimer.current)
    prefetchTimer.current = window.setTimeout(() => {
      prefetchTimer.current = null
      for (const page of pages.slice(activeIndex + 1, activeIndex + 1 + prefetchDepth())) {
        const url = shortPlaybackUrl(page.item)
        if (page.item.isPhoto) prefetchImage(url)
        else prefetchHead(url)
      }
    }, SHORTS_PREFETCH_DELAY_MS)

    // 게스트가 이 편을 펼쳐 본 것으로 적는다. 네 번째면 가입을 청한다.
    const item = pages[activeIndex]?.item
    if (item && activeId) shortsStore.getState().savePlaybackPosition({ entryKey, activeUid: activeId, cycles }, item.id)
    if (isGuest && item && guestShortsGate.record(item.id, guestShortsLimit)) setGuestWall(true)

    return () => {
      if (prefetchTimer.current !== null) window.clearTimeout(prefetchTimer.current)
    }
  }, [activeIndex, activeId, isGuest, allItems.length, pages, hasMore, isLoading, loadError, loadMore, shortsStore, entryKey, cycles, guestShortsLimit])

  const onBlocked = useCallback(
    (characterId: number | null) => {
      // 서버 목록이 이미 걸러 주므로 새로 받기만 하면 사라진다. seed 된 저장소는 직접 걷어낸다.
      if (storeKey === null) void reload()
      else if (characterId !== null) removeCharacter(characterId)
    },
    [reload, removeCharacter, storeKey],
  )

  return (
    <div className="shorts-player">
      <div className="shorts-player__scroller" ref={scroller} {...playerDrag}>
        {pages.map((page, index) => {
          const within = activeIndex < 0 ? index <= SHORTS_RENDER_WINDOW : Math.abs(index - activeIndex) <= SHORTS_RENDER_WINDOW
          return (
            <div
              key={page.uid}
              className="shorts-player__page"
              data-short-id={page.item.id}
              ref={register(page.uid)}
            >
              {within && (
                <ShortPage
                  item={page.item}
                  // 벽이 떠 있는 동안은 세운다 — 뒤에서 소리가 계속 나면 덮인 줄 모른다.
                  isActive={page.uid === activeId && !guestWall}
                  shouldPreload={activeIndex >= 0 && index === activeIndex + 1}
                  isLiked={likedIds.has(page.item.id)}
                  isMuted={isMuted}
                  onLike={() => toggleLike(page.item.id)}
                  onToggleMute={() => setIsMuted((value) => !value)}
                  onBlocked={() => onBlocked(page.item.characterId)}
                  onPurchased={() => void refreshItem(page.item.id, page.item.characterId)}
                />
              )}
            </div>
          )
        })}

      </div>

      {pages.length > 0 && isLoading && <div className="shorts-player__pagination" role="status"><div className="spinner" aria-hidden="true" /><span>{t('쇼츠를 불러오는 중')}</span></div>}
      {pages.length > 0 && hasMore && !isLoading && loadError && <div className="shorts-player__pagination" role="alert"><span>{t('숏츠를 불러오지 못했어요')}</span><button type="button" onClick={() => void loadMore()}>{t('다시 시도')}</button></div>}

      <div className="shorts-player__top">
        <BackCircleButton />
      </div>

      {pages.length === 0 && (
        <div className="shorts-player__state" role={loadError ? 'alert' : 'status'}>
          {!isLoaded ? (
            <><div className="spinner" /><span>{t('숏츠를 불러오는 중이에요')}</span></>
          ) : loadError ? (
            <><strong>{loadError}</strong><button type="button" onClick={() => void reload()}>{t('다시 시도')}</button></>
          ) : (
            <strong>{t('재생할 숏츠가 없어요')}</strong>
          )}
        </div>
      )}

      {/* 게스트가 쇼츠를 볼 만큼 봤을 때 덮는 화면 (iOS guestShortsWall) */}
      {guestWall && (
        <GuestGate
          variant="wall"
          title={t('여기까지가 미리보기예요')}
          body={locale === 'ko-KR' ? `게스트는 ${guestShortsLimit}편까지 펼쳐 볼 수 있어요.\n로그인하면 전부 이어서 볼 수 있어요.` : locale === 'ja-JP' ? `ゲストは${guestShortsLimit}本までショートを視聴できます。\nログインすると続きをすべて視聴できます。` : locale === 'hi-IN' ? `गेस्ट अधिकतम ${guestShortsLimit} शॉर्ट देख सकते हैं।\nसभी देखने के लिए लॉग इन करें।` : locale === 'es-ES' ? `Los invitados pueden abrir hasta ${guestShortsLimit} shorts.\nInicia sesión para seguir viéndolos todos.` : `Guests can open up to ${guestShortsLimit} shorts.\nSign in to keep watching all of them.`}
          secondary={{
            // 목록으로는 돌아갈 수 있다. 훑는 것까지 막으면 무엇을 놓치는지 볼 길이 없어진다.
            label: t('목록으로'),
            onClick: () => {
              setGuestWall(false)
              navigate('/shorts', { replace: true })
            },
          }}
        />
      )}
    </div>
  )
}

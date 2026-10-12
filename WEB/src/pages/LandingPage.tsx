import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { Link, useNavigate, useSearchParams } from 'react-router-dom'
import { AutoPlayVideo } from '../components/AutoPlayVideo'
import { DesktopSidebar } from '../components/DesktopSidebar'
import { MobileNavigationDrawer } from '../components/MobileNavigationDrawer'
import { Icon } from '../components/Icon'
import { PaidLockOverlay } from '../components/PaidLockOverlay'
import { ThemeToggle } from '../components/ThemeToggle'
import { TermsDocumentSheet } from '../components/TermsDocumentSheet'
import { exploreApi } from '../api/exploreApi'
import { shortsApi } from '../api/shortsApi'
import type { ExploreCharacter } from '../api/types'
import { displayTags, orderExplore } from '../domain/exploreTags'
import { pickVariant } from '../domain/mediaVariants'
import { toShortItem, type ShortItem } from '../domain/shortItem'
import { useDragScroll } from '../hooks/useDragScroll'
import { STAGE_NAMES } from '../config/constants'
import { useAuthStore } from '../stores/authStore'
import { useExplorePreferredOrder, useRemoteString, useRemoteInt } from '../stores/remoteConfigStore'
import type { TermsDocumentId } from '../domain/termsDocuments'
import { useLocale } from '../i18n/LocaleProvider'
import './LandingPage.css'
import { localizedBusinessInfo } from '../domain/businessInfo'
import { LandingPricing } from './LandingPricing'
import { AppInstallBar } from '../components/AppInstallBar'
import { QuickLoginSheet } from '../components/QuickLoginSheet'
import { PreregisterDialog } from '../components/PreregisterDialog'
import { preregisterOffer } from '../domain/preregisterOffer'
import { APP_ONLY_NOTICE, APP_ONLY_PARAM, appOnlyFeatureFrom, type AppOnlyFeature } from '../domain/appOnlyFeature'

/** 누르면 화면을 옮기는 대신 앱 사전신청 창을 여는 배너. */
const PREREGISTER_PATH = '#preregister'

const PREREGISTER_BANNER = {
  eyebrow: 'APP',
  title: '핑 PING 앱으로 더 가깝게',
  description: '지금 신청하면 신청자 전용 크레딧 특가가 열려요.',
  action: '앱 다운로드 받기',
  path: PREREGISTER_PATH,
  icon: 'install_mobile',
  tone: 'night',
} as const

const BASE_BANNERS = [
  {
    eyebrow: 'NEW',
    title: '오늘 새로 만날 캐릭터',
    description: '취향에 맞는 캐릭터를 넘겨보고 프로필에서 영상통화를 시작해 보세요.',
    action: '캐릭터 만나기',
    path: '/explore',
    icon: 'auto_awesome',
    tone: 'rose',
  },
  {
    eyebrow: 'PING SHORTS',
    title: '짧게 보고, 마음이 가면 영상통화',
    description: '캐릭터의 새로운 순간을 세로 영상으로 먼저 만나보세요.',
    action: '숏츠 보기',
    path: '/shorts',
    icon: 'play_circle',
    tone: 'violet',
  },
  {
    eyebrow: 'NOTICE',
    title: '안전한 이용을 위한 본인인증 안내',
    description: '연령 확인과 안전한 서비스 이용을 위해 본인인증을 진행할 수 있어요.',
    action: '내용 확인',
    path: '/identity-verification',
    icon: 'verified_user',
    tone: 'mint',
  },
] as const

function fetchLandingCharacters(signal?: AbortSignal): Promise<ExploreCharacter[]> {
  return exploreApi.fetch(24, null, signal).then((page) => page.characters)
}

/** 숏츠도 토큰 없이 200 이다(`auth: 'optional'`) — 랜딩에서 그대로 부른다. */
function fetchLandingShorts(signal?: AbortSignal): Promise<ShortItem[]> {
  return shortsApi
    .fetch({ limit: 12 }, signal)
    .then((page) => (page.shorts ?? []).map(toShortItem).filter((item) => !item.isPhoto))
}

/**
 * 카드 한 장.
 *
 * 커버는 사진이지만 캐릭터마다 프로필 **영상**이 따로 있다. 제타·크랙·베이비챗의 카드는
 * 정지 이미지뿐이라 이 자리가 우리 쪽 차별점이다 — 다만 7장을 한꺼번에 틀면 첫 페인트가
 * 느려지므로 **처음 호버한 순간에만** <video> 를 붙인다. 붙인 뒤에는 남겨서 두 번째
 * 호버가 즉시 돌게 한다.
 *
 * 터치 기기에는 호버가 없다. 그래서 영상은 데스크톱 보너스이고, 사진만으로도 카드가
 * 완성되어야 한다 — 커버는 항상 사진이 먼저 깔린다.
 */
function CharacterCard({
  character,
  tags,
  busy,
  priority,
  onOpen,
}: {
  character: ExploreCharacter
  tags: string[]
  busy: boolean
  priority: boolean
  onOpen: () => void
}) {
  const { t } = useLocale()
  const [hovered, setHovered] = useState(false)
  const [videoMounted, setVideoMounted] = useState(false)
  /**
   * 프레임이 실제로 흐르기 시작했는지. 영상은 이게 참일 때만 사진 위로 뜬다.
   *
   * <video> 는 로딩이 막혀도 오류를 내지 않고 networkState=LOADING 에서 조용히 멈춘다.
   * 그때 무작정 겹치면 사진이 빈 칸으로 덮인다 — 호버 영상은 어디까지나 덤이라,
   * 못 받으면 사진 그대로여야 한다.
   */
  const [rolling, setRolling] = useState(false)
  const originalPhoto = character.profile_photo_url
  const photoSrc = character.profile_photo_thumbnail_url ?? originalPhoto
  const videoSrc = useMemo(
    () => pickVariant(character.variants, character.profile_video_url),
    [character.variants, character.profile_video_url],
  )

  const enterHover = useCallback(() => {
    if (videoSrc) setVideoMounted(true)
    setHovered(true)
  }, [videoSrc])

  const name = character.name ?? t('이름 없음')
  const meta = [character.age, character.job].filter(Boolean).join(' · ')

  return (
    <button
      type="button"
      className="lp-card"
      onClick={onOpen}
      onMouseEnter={enterHover}
      onMouseLeave={() => setHovered(false)}
      onFocus={enterHover}
      onBlur={() => setHovered(false)}
      disabled={busy}
      aria-busy={busy}
      aria-label={`${name}${meta ? `, ${meta}` : ''} — ${t('프로필 보기')}`}
    >
      <div className="lp-card__cover">
        {photoSrc ? (
          <img
            className="lp-card__photo"
            src={photoSrc}
            alt=""
            loading={priority ? 'eager' : 'lazy'}
            fetchPriority={priority ? 'high' : 'auto'}
            decoding="async"
          />
        ) : (
          <span className="lp-card__initial" aria-hidden="true">
            {name.slice(0, 1)}
          </span>
        )}

        {videoMounted && videoSrc && (
          <div className="lp-card__video" data-visible={hovered && rolling ? 'true' : 'false'}>
            <AutoPlayVideo
              src={videoSrc}
              isPlaying={hovered}
              loop
              muted
              fit="cover"
              poster={photoSrc ?? originalPhoto}
              onTimeUpdate={(current) => {
                if (current > 0) setRolling(true)
              }}
            />
          </div>
        )}

        {character.call_enabled && (
          <span className="lp-card__badge">
            <span className="material-symbols-rounded" aria-hidden="true">
              videocam
            </span>
            {t('영상통화')}
          </span>
        )}

        <div className="lp-card__scrim">
          <strong className="lp-card__name">{name}</strong>
          {meta && <span className="lp-card__meta">{meta}</span>}
        </div>

        <span className="lp-card__hover-cta" aria-hidden="true">
          {t(busy ? '여는 중…' : '프로필 보기')}
        </span>
      </div>

      <div className="lp-card__body">
        {character.description && <p className="lp-card__desc">{character.description}</p>}
        {tags.length > 0 && (
          <p className="lp-card__tags">
            {tags.map((tag) => (
              <span key={tag}>#{tag}</span>
            ))}
          </p>
        )}
      </div>
    </button>
  )
}

/**
 * 숏츠 레일 한 칸.
 *
 * 베이비챗·크랙의 가로 레일과 같은 자리다. 앱의 숏츠 탭에 있는 것을 랜딩으로 끌어와,
 * "앱을 열어야 보이는 것"을 없앤다. 커버는 썸네일이고 호버에서만 영상이 돈다 —
 * 12칸을 한꺼번에 틀면 랜딩이 무거워진다.
 */
function ShortTile({ item, onOpen }: { item: ShortItem; onOpen: () => void }) {
  const { t } = useLocale()
  const [hovered, setHovered] = useState(false)
  const [mounted, setMounted] = useState(false)
  const [rolling, setRolling] = useState(false)
  // 잠긴 유료 편은 호버해도 영상을 붙이지 않는다 — 서버도 원본 주소를 안 주지만 화면에서 한 번 더 막는다.
  const src = useMemo(
    () => (item.paidLocked ? null : pickVariant(item.variants, item.videoUrl)),
    [item.paidLocked, item.variants, item.videoUrl],
  )
  // 잠긴 편의 썸네일은 서버가 흐린 사본을 준다. 없으면 캐릭터 프로필 사진으로 떨어지지 않고 막만 남긴다.
  const cover = item.thumbnailUrl ?? (item.paidLocked ? null : item.photoUrl)

  const enterHover = useCallback(() => {
    if (src) setMounted(true)
    setHovered(true)
  }, [src])

  return (
    <button
      type="button"
      className="lp-short"
      onClick={onOpen}
      onMouseEnter={enterHover}
      onMouseLeave={() => setHovered(false)}
      onFocus={enterHover}
      onBlur={() => setHovered(false)}
      aria-label={`${item.characterName || t('숏츠')} — ${t('숏츠 보기')}${item.paidLocked ? ` · ${t('너에게만')}` : ''}`}
    >
      {cover && <img className="lp-short__cover" src={cover} alt="" loading="lazy" decoding="async" />}
      {mounted && src && (
        <div className="lp-short__video" data-visible={hovered && rolling ? 'true' : 'false'}>
          <AutoPlayVideo
            src={src}
            isPlaying={hovered}
            loop
            muted
            fit="cover"
            poster={cover}
            onTimeUpdate={(current) => {
              if (current > 0) setRolling(true)
            }}
          />
        </div>
      )}
      {item.paidLocked ? (
        <PaidLockOverlay price={item.paidOffer?.price} compact />
      ) : (
        <span className="lp-short__play" aria-hidden="true">
          <Icon name="play_arrow" size={18} />
        </span>
      )}
      {item.characterName && <span className="lp-short__name">{item.characterName}</span>}
    </button>
  )
}

const BANNER_DRAG_SLOP_PX = 8

/**
 * 로그인 전에 보이는 공개 첫 화면 — 이자 앱의 첫 화면.
 *
 * 예전에는 히어로 카피 → 캐릭터 → 설명 순서에 "앱 열기" 버튼이 달려 있었다. 제타·크랙·
 * 베이비챗에는 그 문이 없다 — 로그아웃 상태에서 이미 앱 안이고, 사이드바·탭·레일이 전부
 * 그대로 보인다. 로그인은 나중에, 필요할 때 요구한다.
 *
 * 그래서 랜딩이 앱 셸을 그대로 입는다:
 *   - 데스크톱은 앱과 **같은 `DesktopSidebar`** (컴포넌트 하나를 공유해서 둘이 못 어긋난다)
 *   - 모바일은 앱과 같은 탭 구성(`APP_NAVIGATION_ITEMS`)의 하단 탭바
 *   - 본문은 캐릭터 격자 + 숏츠 레일 — 앱의 탐색·숏츠 탭을 미리 펼쳐 놓은 것
 * 어느 것을 누르든 `enter()` 가 게스트 세션을 발급하고 앱 안쪽 경로로 넘긴다.
 *
 * 캐릭터 목록은 토큰 없이도 200 이라 세션을 만들지 않고 그대로 부른다.
 * 세션은 사용자가 카드를 눌렀을 때 처음 생긴다 — 구경만 하고 떠나는 방문자마다
 * 게스트 레코드를 만들지 않기 위해서다.
 */
export default function LandingPage() {
  const { locale, t } = useLocale()
  const navigate = useNavigate()
  const authStatus = useAuthStore((state) => state.status)
  const continueAsGuest = useAuthStore((state) => state.continueAsGuest)
  const companyInfo = useRemoteString('company_info')
  const displayedCompanyInfo = localizedBusinessInfo(companyInfo, locale)

  const [characters, setCharacters] = useState<ExploreCharacter[]>([])
  const [loadState, setLoadState] = useState<'loading' | 'ready' | 'error'>('loading')
  const [activeTag, setActiveTag] = useState('전체')
  const [shorts, setShorts] = useState<ShortItem[]>([])
  const [enteringPath, setEnteringPath] = useState<string | null>(null)
  const [scrolled, setScrolled] = useState(false)
  const [presentedDocument, setPresentedDocument] = useState<TermsDocumentId | null>(null)
  // 양끝에 복제 슬라이드를 하나씩 둔다. 실제 1번은 position 1에서 시작한다.
  // 3→1은 마지막 복제본까지 한 칸 이동한 뒤, 보이지 않게 실제 1번으로 되감는다.
  const [storedBannerPosition, setBannerPosition] = useState(1)
  const [bannerDragX, setBannerDragX] = useState(0)
  const [bannerDragging, setBannerDragging] = useState(false)
  const [bannerJumping, setBannerJumping] = useState(false)
  /** 마우스를 올렸거나 키보드 포커스가 들어온 동안은 자동 전환을 멈춘다. */
  const [bannerHeld, setBannerHeld] = useState(false)
  const bannerGesture = useRef<{ pointerId: number; startX: number } | null>(null)
  const bannerDidDrag = useRef(false)
  const chipsDrag = useDragScroll<HTMLDivElement>('x')
  const shortsDrag = useDragScroll<HTMLDivElement>('x')
  // 사전신청 배너는 운영 스위치가 켜져 있을 때만 맨 앞에 선다. 꺼져 있으면 서버도 신청과
  // 특가 결제를 받지 않으므로, 눌러도 되는 게 없는 배너를 걸어 두지 않는다.
  const preregisterEnabled = useRemoteString('promo.preregister.enabled') === 'true'
  const banners = useMemo(
    () => (preregisterEnabled ? [PREREGISTER_BANNER, ...BASE_BANNERS] : [...BASE_BANNERS]),
    [preregisterEnabled],
  )
  const bannerCount = banners.length
  // 사전신청 보너스. 0 이면 주지 않기로 한 것이라 배너에도 적지 않는다.
  const preregisterBonus = useRemoteInt('promo.preregister.bonus_credits', 0)
  const preregisterBonusLine =
    locale === 'ko-KR'
      ? `지금 다운로드하면 ${preregisterBonus.toLocaleString(locale)} 크레딧을 드려요`
      : locale === 'ja-JP'
        ? `今ダウンロードすると ${preregisterBonus.toLocaleString(locale)} クレジットをプレゼント`
        : locale === 'hi-IN' ? `अभी डाउनलोड करें और ${preregisterBonus.toLocaleString(locale)} क्रेडिट पाएँ` : `Download now and get ${preregisterBonus.toLocaleString(locale)} credits`
  // 앱 전용 기능(채팅·모닝콜) 진입점에서 왔으면(`?preregister=chat`) 사전신청 창을 바로 열고
  // 왜 왔는지 안내를 얹는다. 홈은 그 진입점에서 새로 올라오므로 첫 렌더에 한 번 읽으면 된다.
  const [appOnlyFeature, setAppOnlyFeature] = useState<AppOnlyFeature | null>(() =>
    appOnlyFeatureFrom(window.location.search),
  )
  const [showPreregister, setShowPreregister] = useState(appOnlyFeature !== null)
  const [searchParams, setSearchParams] = useSearchParams()
  // 쿼리는 한 번 읽고 지운다 — 새로고침·뒤로가기로 창이 다시 뜨지 않게.
  useEffect(() => {
    if (!searchParams.has(APP_ONLY_PARAM)) return
    const next = new URLSearchParams(searchParams)
    next.delete(APP_ONLY_PARAM)
    setSearchParams(next, { replace: true })
  }, [searchParams, setSearchParams])
  const [showQuickLogin, setShowQuickLogin] = useState(false)
  // 원격 설정이 늦게 도착해 배너 수가 줄면 저장된 위치가 범위를 벗어날 수 있다.
  const bannerPosition = Math.min(storedBannerPosition, bannerCount + 1)
  const activeBanner = (bannerPosition - 1 + bannerCount) % bannerCount
  const bannerSlides = [banners[bannerCount - 1], ...banners, banners[0]]

  const moveBanner = useCallback((direction: -1 | 1) => {
    setBannerPosition((value) =>
      Math.max(0, Math.min(bannerCount + 1, value + direction)),
    )
  }, [bannerCount])

  // 배너를 보고 있는 동안 밑에서 슬라이드가 바뀌면, 누르려던 CTA 대신 다음 배너의
  // 목적지로 끌려간다(실제로 "내용 확인"을 누르려다 탐색으로 갔다). 손이 올라와 있거나
  // 포커스가 머무는 동안, 그리고 모션을 줄인 환경에서는 자동 전환을 멈춘다.
  useEffect(() => {
    if (bannerDragging || bannerHeld || showPreregister) return undefined
    if (window.matchMedia('(prefers-reduced-motion: reduce)').matches) return undefined
    const timer = window.setInterval(() => {
      moveBanner(1)
    }, 5200)
    return () => window.clearInterval(timer)
  }, [bannerDragging, bannerHeld, moveBanner, showPreregister])

  const beginBannerSwipe = useCallback((event: React.PointerEvent<HTMLDivElement>) => {
    if (event.pointerType === 'mouse' && event.button !== 0) return
    bannerGesture.current = { pointerId: event.pointerId, startX: event.clientX }
    bannerDidDrag.current = false
    setBannerDragging(true)
  }, [])

  const moveBannerSwipe = useCallback((event: React.PointerEvent<HTMLDivElement>) => {
    const gesture = bannerGesture.current
    if (!gesture || gesture.pointerId !== event.pointerId) return
    const distance = event.clientX - gesture.startX
    // 끌기 시작한 뒤에만 포인터를 캡처한다. 누르자마자 캡처하면 click이 버튼이 아니라 트랙으로 간다.
    if (!bannerDidDrag.current && Math.abs(distance) > BANNER_DRAG_SLOP_PX) {
      bannerDidDrag.current = true
      event.currentTarget.setPointerCapture(event.pointerId)
    }
    setBannerDragX(distance)
  }, [])

  const endBannerSwipe = useCallback((event: React.PointerEvent<HTMLDivElement>) => {
    const gesture = bannerGesture.current
    if (!gesture || gesture.pointerId !== event.pointerId) return
    const distance = event.clientX - gesture.startX
    const threshold = Math.min(100, Math.max(52, event.currentTarget.clientWidth * 0.08))
    if (distance <= -threshold) {
      moveBanner(1)
    } else if (distance >= threshold) {
      moveBanner(-1)
    }
    bannerGesture.current = null
    setBannerDragX(0)
    setBannerDragging(false)
  }, [moveBanner])

  const finishBannerTransition = useCallback(() => {
    let destination: number | null = null
    if (bannerPosition === 0) destination = bannerCount
    if (bannerPosition === bannerCount + 1) destination = 1
    if (destination === null) return

    // 같은 프레임에서 transition을 끄고 실제 슬라이드로 순간 이동한 다음 다시 켠다.
    setBannerJumping(true)
    setBannerPosition(destination)
    window.requestAnimationFrame(() => {
      window.requestAnimationFrame(() => setBannerJumping(false))
    })
  }, [bannerCount, bannerPosition])

  const cancelBannerSwipe = useCallback(() => {
    bannerGesture.current = null
    bannerDidDrag.current = false
    setBannerDragX(0)
    setBannerDragging(false)
  }, [])

  const retryCharacters = useCallback(async () => {
    setLoadState('loading')
    try {
      setCharacters(await fetchLandingCharacters())
      setLoadState('ready')
    } catch {
      setLoadState('error')
    }
  }, [])

  useEffect(() => {
    const controller = new AbortController()
    void fetchLandingCharacters(controller.signal)
      .then((result) => {
        setCharacters(result)
        setLoadState('ready')
      })
      .catch(() => {
        // 목록을 못 받아도 랜딩 자체는 서야 한다. 오류 안내와 재시도만 격자 자리에 둔다.
        if (!controller.signal.aborted) setLoadState('error')
      })
    return () => controller.abort()
  }, [])

  // 숏츠 레일. 못 받으면 레일만 통째로 빠진다 — 랜딩의 본체는 캐릭터 격자다.
  useEffect(() => {
    const controller = new AbortController()
    void fetchLandingShorts(controller.signal)
      .then(setShorts)
      .catch(() => {})
    return () => controller.abort()
  }, [])

  // 상단바는 스크롤 전에는 배경 없이 떠 있고, 내려가면 경계선이 생긴다(레퍼런스 3곳 공통).
  useEffect(() => {
    const onScroll = () => setScrolled(window.scrollY > 8)
    onScroll()
    window.addEventListener('scroll', onScroll, { passive: true })
    return () => window.removeEventListener('scroll', onScroll)
  }, [])

  const preferredOrder = useExplorePreferredOrder()
  const tagged = useMemo(
    () =>
      orderExplore(characters, preferredOrder).map((character) => ({
        character,
        tags: displayTags(character),
      })),
    [characters, preferredOrder],
  )

  const tags = useMemo(() => {
    const seen = new Set<string>()
    for (const { tags: list } of tagged) for (const tag of list) seen.add(tag)
    return [...seen]
  }, [tagged])

  const shown = useMemo(
    () =>
      activeTag === '전체' ? tagged : tagged.filter(({ tags: list }) => list.includes(activeTag)),
    [tagged, activeTag],
  )

  /**
   * 게스트 세션을 만들고 앱 안으로 들어간다.
   *
   * 캐릭터 카드는 프로필로, 나머지 진입점은 각 기능 화면으로 간다. 세션 발급이
   * 실패하면 로그인 화면으로 보내 사용자가 막힌 이유를 알 수 있게 한다.
   */
  const enter = useCallback(
    async (to: string) => {
      if (enteringPath !== null || authStatus === 'booting') return
      setEnteringPath(to)
      try {
        // 기존 회원·게스트 세션은 그대로 유지한다. 세션이 없는 방문자만 게스트로 시작한다.
        if (authStatus === 'signedOut') await continueAsGuest()
        navigate(to)
      } catch {
        navigate('/login', { state: { from: to } })
      } finally {
        setEnteringPath(null)
      }
    },
    [authStatus, continueAsGuest, enteringPath, navigate],
  )

  const signedIn = authStatus === 'member' || authStatus === 'guest'

  /** 고른 특가 상품으로 결제하러 간다. 결제는 회원만 할 수 있다. */
  /**
   * 고른 특가 상품으로 결제하러 간다. 결제는 회원만 할 수 있다.
   *
   * 로그인하지 않았으면 화면을 옮기지 않고 간이 로그인을 띄운다. 특가 창은 그 뒤에 그대로
   * 남아 있어서 로그인을 그만두면 고르던 화면으로 돌아온다. 로그인이 끝나면 MY 화면이
   * 고른 상품의 결제 화면을 바로 연다(`preregisterOffer.activeClaim`).
   */
  const goToCheckout = useCallback(() => {
    setShowQuickLogin(false)
    setShowPreregister(false)
    navigate('/my')
  }, [navigate])
  const checkoutOffer = useCallback(() => {
    if (authStatus === 'member') {
      goToCheckout()
      return
    }
    setShowQuickLogin(true)
  }, [authStatus, goToCheckout])

  const openPreregister = useCallback(() => {
    // 상품을 고르고 로그인하러 갔다가 돌아온 사람은 창을 다시 거치지 않는다.
    if (preregisterOffer.activeClaim() !== null) {
      checkoutOffer()
      return
    }
    setShowPreregister(true)
  }, [checkoutOffer])
  const busy = enteringPath !== null || authStatus === 'booting'

  /** 홈 탭을 눌렀을 때. 이미 홈이므로 이동 대신 맨 위로 올린다(탭바의 관례). */
  const scrollToTop = useCallback(() => {
    window.scrollTo({ top: 0, behavior: 'smooth' })
  }, [])

  return (
    <div className="lp">
      {/*
        앱과 같은 사이드바. ≥1024px 에서만 뜬다.

        홈(`/home`)만 예외로 그냥 둔다 — 이 화면이 곧 홈이라 세션을 만들 이유가 없다.
        나머지 탭은 앱 안쪽이므로 enter 가 게스트 세션을 먼저 발급한다.
      */}
      <DesktopSidebar onNavigate={(path) => (path === '/home' ? scrollToTop() : void enter(path))} />

      <div className="lp-main">
        {/* 사이드바가 없는 좁은 화면 전용 상단바. 데스크톱에서는 사이드바가 이 역할을 한다. */}
        <header className={`lp-bar${scrolled ? ' lp-bar--stuck' : ''}`}>
          <div className="lp-wrap lp-bar__inner">
            <MobileNavigationDrawer
              className="lp-bar__menu"
              disabled={busy}
              onNavigate={(path) => (path === '/home' ? scrollToTop() : void enter(path))}
            />
            <a className="lp-brand" href="#top">
              핑 <span>PING</span> - {t('AI 영상통화')}
            </a>
            <ThemeToggle className="lp-bar__theme" />
            {!signedIn && (
              <Link className="lp-bar__login" to="/login">
                {t('로그인')}
              </Link>
            )}
          </div>
        </header>

        <main id="top">
        <section className="lp-promos" aria-label={t('이벤트와 공지')}>
          <div className="lp-wrap">
            <div
              className="lp-promos__viewport"
              aria-roledescription="carousel"
              onMouseEnter={() => setBannerHeld(true)}
              onMouseLeave={() => setBannerHeld(false)}
              onFocusCapture={() => setBannerHeld(true)}
              onBlurCapture={() => setBannerHeld(false)}
            >
              <div
                className={`lp-promos__track${bannerDragging ? ' is-dragging' : ''}${bannerJumping ? ' is-jumping' : ''}`}
                style={{ transform: `translateX(calc(-${bannerPosition * 100}% + ${bannerDragX}px))` }}
                onPointerDown={beginBannerSwipe}
                onPointerMove={moveBannerSwipe}
                onPointerUp={endBannerSwipe}
                onPointerCancel={cancelBannerSwipe}
                onPointerLeave={(event) => {
                  // 끌기 전(캡처 전)에 포인터가 트랙을 벗어나면 pointerup이 오지 않으므로 여기서 정리한다.
                  const gesture = bannerGesture.current
                  if (!gesture || gesture.pointerId !== event.pointerId) return
                  if (event.currentTarget.hasPointerCapture(event.pointerId)) return
                  cancelBannerSwipe()
                }}
                onTransitionEnd={finishBannerTransition}
              >
                {bannerSlides.map((banner, slideIndex) => {
                  const isVisible = slideIndex === bannerPosition
                  return (
                  <button
                    key={`${banner.title}-${slideIndex}`}
                    type="button"
                    className="lp-promo"
                    data-tone={banner.tone}
                    tabIndex={isVisible ? 0 : -1}
                    aria-hidden={!isVisible}
                    onClick={() => {
                      if (bannerDidDrag.current) return
                      if (banner.path === PREREGISTER_PATH) {
                        openPreregister()
                        return
                      }
                      void enter(banner.path)
                    }}
                  >
                    {banner.path === PREREGISTER_PATH ? (
                      <>
                        <span className="lp-app__glow" aria-hidden="true" />
                        <span className="lp-promo__copy lp-app__copy">
                          <span className="lp-app__badge">
                            <img src="/images/promo/app-icon.webp" alt="" width={34} height={34} />
                            <span>PING APP</span>
                          </span>
                          <strong>{t(banner.title)}</strong>
                          <span className="lp-promo__description">
                            {preregisterBonus > 0 ? preregisterBonusLine : t(banner.description)}
                          </span>
                          <span className="lp-app__cta">
                            <Icon name="download" size={17} bold />
                            {t(banner.action)}
                          </span>
                        </span>
                        <span className="lp-app__phones" aria-hidden="true">
                          <span className="lp-app__phone lp-app__phone--back">
                            <img src="/images/promo/app-explore.webp" alt="" loading="lazy" />
                          </span>
                          <span className="lp-app__phone lp-app__phone--front">
                            <img src="/images/promo/app-call.webp" alt="" loading="lazy" />
                          </span>
                        </span>
                      </>
                    ) : (
                      <>
                        <span className="lp-promo__copy">
                          <span className="lp-promo__eyebrow">{banner.eyebrow}</span>
                          <strong>{t(banner.title)}</strong>
                          <span className="lp-promo__description">{t(banner.description)}</span>
                          <span className="lp-promo__action">
                            {t(banner.action)}
                            <Icon name="arrow_forward" size={15} bold />
                          </span>
                        </span>
                        <span className="lp-promo__art" aria-hidden="true">
                          <Icon name={banner.icon} size={54} filled />
                        </span>
                      </>
                    )}
                  </button>
                  )
                })}
              </div>

              <button
                type="button"
                className="lp-promos__arrow lp-promos__arrow--prev"
                aria-label={t('이전 배너')}
                onClick={() => moveBanner(-1)}
              >
                <Icon name="chevron_left" size={22} bold />
              </button>
              <button
                type="button"
                className="lp-promos__arrow lp-promos__arrow--next"
                aria-label={t('다음 배너')}
                onClick={() => moveBanner(1)}
              >
                <Icon name="chevron_right" size={22} bold />
              </button>

              <div className="lp-promos__dots" aria-label={t('배너 선택')}>
                {banners.map((banner, bannerIndex) => (
                  <button
                    key={banner.title}
                    type="button"
                    className={bannerIndex === activeBanner ? 'is-active' : ''}
                    aria-label={
                      locale === 'ko-KR'
                        ? `${bannerIndex + 1}번째 배너`
                        : locale === 'ja-JP'
                          ? `${bannerIndex + 1}番目のバナー`
                          : locale === 'hi-IN' ? `बैनर ${bannerIndex + 1}` : `Banner ${bannerIndex + 1}`
                    }
                    aria-current={bannerIndex === activeBanner ? 'true' : undefined}
                    onClick={() => setBannerPosition(bannerIndex + 1)}
                  />
                ))}
              </div>
            </div>
          </div>
        </section>

        <section id="characters" className="lp-feed">
          <div className="lp-wrap">
            <div className="lp-feed__head">
              <h1>{t('지금 만날 수 있는 캐릭터')}</h1>
              <p>{t('캐릭터를 눌러 프로필을 보고 영상통화를 시작해 보세요.')}</p>
            </div>
          </div>

          {tags.length > 0 && (
            <div className="lp-chips">
              <div className="lp-wrap lp-chips__row" role="tablist" aria-label={t('태그 필터')} {...chipsDrag}>
                {['전체', ...tags].map((tag) => (
                  <button
                    key={tag}
                    type="button"
                    role="tab"
                    className="lp-chip"
                    aria-selected={tag === activeTag}
                    onClick={() => setActiveTag(tag)}
                  >
                    {tag === '전체' ? t('전체') : `#${tag}`}
                  </button>
                ))}
              </div>
            </div>
          )}

          <div className="lp-wrap">
            {loadState === 'loading' ? (
              <div className="lp-grid" aria-label={t('캐릭터를 불러오는 중')} aria-busy="true">
                {Array.from({ length: 8 }, (_, index) => (
                  <div key={index} className="lp-card lp-card--skeleton" aria-hidden="true">
                    <div className="lp-card__cover" />
                    <div className="lp-card__body">
                      <span className="lp-sk" />
                      <span className="lp-sk lp-sk--short" />
                    </div>
                  </div>
                ))}
              </div>
            ) : loadState === 'error' ? (
              <div className="lp-empty" role="alert">
                <strong>{t('캐릭터를 불러오지 못했어요.')}</strong>
                <span>{t('연결을 확인하고 다시 시도해 주세요.')}</span>
                <button type="button" onClick={() => void retryCharacters()}>
                  {t('다시 불러오기')}
                </button>
              </div>
            ) : shown.length === 0 ? (
              <div className="lp-empty">
                <strong>{t('이 태그의 캐릭터는 아직 없어요.')}</strong>
                <button type="button" onClick={() => setActiveTag('전체')}>
                  {t('전체 보기')}
                </button>
              </div>
            ) : (
              <div className="lp-grid">
                {shown.map(({ character, tags: list }, index) => (
                  <CharacterCard
                    key={character.id}
                    character={character}
                    tags={list}
                    busy={enteringPath === `/characters/${character.id}`}
                    priority={index < 4}
                    onOpen={() => void enter(`/characters/${character.id}`)}
                  />
                ))}
              </div>
            )}
          </div>
        </section>

        {shorts.length > 0 && (
          <section id="shorts" className="lp-rail">
            <div className="lp-wrap lp-rail__head">
              <h2>{t('숏츠')}</h2>
              <button type="button" className="lp-rail__more" onClick={() => void enter('/shorts')}>
                {t('더 보기')}
                <Icon name="chevron_right" size={16} bold />
              </button>
            </div>
            <div className="lp-wrap lp-rail__row" {...shortsDrag}>
              {shorts.map((item) => (
                <ShortTile
                  key={item.id}
                  item={item}
                  onOpen={() => void enter(`/shorts/player?start=${item.id}`)}
                />
              ))}
            </div>
          </section>
        )}

        <section id="how" className="lp-section">
          <div className="lp-wrap">
            <h2>{t('이렇게 가까워집니다')}</h2>
            <p className="lp-section__lead">
              {t('처음부터 가까운 사이는 없습니다. 통화를 넘길 때마다 한 칸씩 올라갑니다.')}
            </p>
            <ol className="lp-steps">
              <li className="lp-step">
                <b>STAGE 1</b>
                <h3>{t(STAGE_NAMES[0])}</h3>
                <p>{t('서로를 처음 알아가는 자리. 짧은 대화로 분위기를 봅니다.')}</p>
              </li>
              <li className="lp-step">
                <b>STAGE 2</b>
                <h3>{t(STAGE_NAMES[1])}</h3>
                <p>{t('말이 조금씩 편해집니다. 통화에서 나눈 이야기가 다음 대화로 이어집니다.')}</p>
              </li>
              <li className="lp-step">
                <b>STAGE 3</b>
                <h3>{t(STAGE_NAMES[2])}</h3>
                <p>{t('여자친구가 되면 앱에서 텍스트 채팅과 모닝콜을 쓸 수 있어요. 아침마다 먼저 전화가 옵니다.')}</p>
              </li>
            </ol>
          </div>
        </section>

        <LandingPricing onShowRefundPolicy={() => setPresentedDocument('paymentTerms')} />

        <section id="notice" className="lp-section lp-section--notice">
          <div className="lp-wrap">
            <h2>{t('알아두실 것')}</h2>
            <div className="lp-notice">
              <p>
                <b>{t('모든 캐릭터는 생성형 AI로 만든 가상 인물입니다.')}</b> {t('실존 인물을 모델로 하지 않으며, 대화·음성·이미지·영상은 AI가 만들어 낸 것입니다.')}
              </p>
              <p>
                {t('이용에는 만 18세 이상 확인과 약관 동의가 필요합니다. 성인 전용 콘텐츠는 별도 본인확인을 통과한 만 19세 이상만 이용할 수 있습니다. 부적절한 콘텐츠는 앱 안에서 신고·차단할 수 있고, 접수된 신고는 검토 후 조치합니다.')}
              </p>
            </div>
          </div>
        </section>
        </main>

        <footer className="lp-footer">
          <div className="lp-wrap">
            {/* 기관 로고는 사용 규정이 따로 있어 글자만 둔다. */}
            <div className="lp-support">
              <span className="lp-support__tag">{t('함께합니다')}</span>
              <div>
                <b>{t('과학기술정보통신부 · AI·SW마에스트로')}</b>
                <small>
                  {t('본 서비스는 과학기술정보통신부 AI·SW마에스트로 과정에서 진행 중인 프로젝트입니다.')}
                </small>
              </div>
            </div>
            <div className="lp-foot">
              <div className="lp-foot__legal">
                <span>© 핑 PING - AI 영상통화</span>
                <button type="button" onClick={() => setPresentedDocument('termsOfService')}>{t('이용약관')}</button>
                <button type="button" onClick={() => setPresentedDocument('privacyPolicy')}>{t('개인정보처리방침')}</button>
                <button type="button" onClick={() => setPresentedDocument('paymentTerms')}>{t('취소·환불 규정')}</button>
                <a href="mailto:owner@example.com">owner@example.com</a>
              </div>
              <div className="lp-foot__company">{displayedCompanyInfo}</div>
            </div>
          </div>
        </footer>
      </div>

      {/* 홈 화면 설치는 사전신청과 별개다. 창이 떠 있는 동안에는 겹치지 않게 치운다. */}
      {!showPreregister && presentedDocument === null && <AppInstallBar />}
      <QuickLoginSheet
        open={showQuickLogin}
        onClose={() => setShowQuickLogin(false)}
        onSignedIn={goToCheckout}
        returnTo="/my"
      />
      <PreregisterDialog
        open={showPreregister}
        onClose={() => {
          setShowPreregister(false)
          setAppOnlyFeature(null)
        }}
        onCheckout={checkoutOffer}
        onShowDocument={setPresentedDocument}
        notice={appOnlyFeature !== null ? t(APP_ONLY_NOTICE) : null}
      />
      <TermsDocumentSheet document={presentedDocument} onClose={() => setPresentedDocument(null)} />

    </div>
  )
}

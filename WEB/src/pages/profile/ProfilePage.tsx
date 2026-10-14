import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { useNavigate, useParams } from 'react-router-dom'
import { GalleryViewer } from './GalleryViewer'
import { GirlfriendGateSheet } from './GirlfriendGateSheet'
import { ProfileFlipCard } from './ProfileFlipCard'
import { profileFacts, profileTmiItems } from '../../domain/profileCard'
import { BlockConfirmDialog } from '../../components/BlockConfirmDialog'
import { HeartBurst } from '../../components/HeartBurst'
import { Icon } from '../../components/Icon'
import { ReportSheet } from '../../components/ReportSheet'
import { BackCircleButton } from '../../components/ScreenHeader'
import { Sheet } from '../../components/Sheet'
import { VideoThumbnail } from '../../components/VideoThumbnail'
import { characterApi } from '../../api/characterApi'
import { ApiError } from '../../api/client'
import { galleryApi } from '../../api/galleryApi'
import { moderationApi } from '../../api/moderationApi'
import { openVideoCall } from '../../call/openVideoCall'
import type { CallStageOption, CharacterProfileDetail, GalleryPost } from '../../api/types'
import { relationshipStageLabels } from '../../domain/callStageCatalog'
import { compareByRecency, parseDate } from '../../domain/dates'
import { galleryThumbnail, hasViewableMedia, isGirlfriendOnly } from '../../domain/galleryPost'
import { AdultLockOverlay } from '../../components/AdultLockOverlay'
import { useAudienceStore } from '../../stores/audienceStore'
import { PaidContentSheet } from '../../components/PaidContentSheet'
import { PaidLockOverlay } from '../../components/PaidLockOverlay'
import { paidOfferOf } from '../../domain/paidContent'
import { classifyProfileFailure, type ProfileFailure } from '../../domain/profileAccess'
import { appOnlyPreregisterPath } from '../../domain/appOnlyFeature'
import { parseCharacterId } from '../../domain/routeParams'
import { useAdultLock } from '../../hooks/useAdultLock'
import { useDragScroll } from '../../hooks/useDragScroll'
import { useSafeBack } from '../../hooks/useSafeBack'
import { useGirlfriendStage, usePrice } from '../../stores/remoteConfigStore'
import { useStageStore } from '../../stores/stageStore'
import { useLocale } from '../../i18n/LocaleProvider'
import { useFreeAccess } from '../../stores/pricingStore'
import './ProfilePage.css'

/** 여자친구 전용 탭 이름. 탭 라벨·잠금 문구·빈 상태가 모두 이 값을 쓴다. */
const GIRLFRIEND_ONLY_TITLE = '너에게만'

/** 프로필을 못 그리는 상태별 문구. 'error' 만 재시도하고, 나머지는 재시도로 풀리지 않는다. */
const PROFILE_FAILURE_VIEWS: Record<ProfileFailure, { icon: string; title: string; body: string; action: string }> = {
  notFound: {
    icon: 'person_off',
    title: '찾을 수 없는 캐릭터예요',
    body: '삭제되었거나 주소가 잘못되었어요.',
    action: '탐색으로 가기',
  },
  identityRequired: {
    icon: 'lock',
    title: '본인인증이 필요한 캐릭터예요',
    body: '성인 전용 캐릭터는 본인인증을 마친 만 19세 이상만 볼 수 있어요.',
    action: '본인인증 하러 가기',
  },
  selfDeclareRequired: {
    icon: 'lock',
    title: 'adultGate.selfDeclare.profileTitle',
    body: 'adultGate.selfDeclare.profileBody',
    action: 'adultGate.selfDeclare.cta',
  },
  regionBlocked: {
    icon: 'public_off',
    title: 'adultGate.blocked.lockTitle',
    body: 'adultGate.blocked.message',
    action: '탐색으로 가기',
  },
  adultRequired: {
    icon: 'lock',
    title: '이용할 수 없는 캐릭터예요',
    body: '미성년 회원은 성인 전용 캐릭터를 볼 수 없어요.',
    action: '탐색으로 가기',
  },
  unavailable: {
    icon: 'lock',
    title: '이용할 수 없는 캐릭터예요',
    body: '이 캐릭터는 지금 볼 수 없어요.',
    action: '탐색으로 가기',
  },
  error: {
    icon: 'wifi_off',
    title: '프로필을 불러오지 못했어요',
    body: '연결을 확인하고 다시 시도해 주세요.',
    action: '다시 시도',
  },
}

/** 그리드 한 칸 — 갤러리 게시글(iOS `ProfileTile.post`). */
interface Tile {
  id: string
  post: GalleryPost
  createdAt: Date | null
  isVideo: boolean
}

const toTile = (post: GalleryPost): Tile => ({
  id: `post-${post.id}`,
  post,
  createdAt: parseDate(post.created_at),
  isVideo: galleryThumbnail(post)?.isVideo === true,
})

/**
 * 캐릭터 프로필. iOS `ProfileView` 대응.
 *
 * 하단 그리드는 **갤러리 게시글만** 올린 순서대로 세운다. 숏츠는 넣지 않는다 — 한 영상을
 * 게시글과 숏츠로 함께 올리면 둘이 같은 파일을 가리켜서, 합쳐 놓으면 같은 영상이 두 번 뜬다.
 * 숏츠는 숏츠 탭에서 보는 것으로 두고, 프로필은 게시물만 보여 준다(iOS 1152ea9). 그래서 웹은
 * 프로필에서 숏츠를 아예 부르지 않는다(iOS 는 미사용 요청이 남아 있다 — README 웹 차이).
 * **공개 / 여자친구 전용**으로 가른다 — 볼 수 있는 사람이 아예 달라서 섞으면 뒤엉킨다.
 *
 * 헤더 우측 ellipsis 가 신고·차단 진입점이다(App Store 1.2). 차단하면 프로필을 나간다.
 */
export default function ProfilePage() {
  const { locale, t } = useLocale()
  const { characterId = '' } = useParams()
  const navigate = useNavigate()
  const safeBack = useSafeBack('/explore')
  const numericId = parseCharacterId(characterId)

  const applyStage = useStageStore((state) => state.applyOne)
  const stage = useStageStore((state) => {
    const value = state.stages[characterId]
    return value !== undefined && value > 0 ? value : null
  })
  const [detail, setDetail] = useState<CharacterProfileDetail | null>(null)
  const [profileState, setProfileState] = useState<'loading' | 'ready' | ProfileFailure>(
    numericId === null ? 'notFound' : 'loading',
  )
  const [reloadKey, setReloadKey] = useState(0)
  const [posts, setPosts] = useState<GalleryPost[]>([])
  const [loadingPosts, setLoadingPosts] = useState(true)
  const [tab, setTab] = useState<'all' | 'girlfriendOnly'>('all')
  const tabsRef = useRef<HTMLDivElement | null>(null)

  /**
   * 탭을 바꾸면 탭 줄까지 스크롤을 올린다. "너에게만"은 잠금 안내 한 줄뿐이라 내용 높이가
   * 확 줄어드는데, 스크롤 위치가 그대로 남으면 탭 줄까지 화면 밖으로 밀려나
   * 빈 화면만 보이고 되돌아갈 길이 사라졌다.
   */
  const selectTab = useCallback((next: 'all' | 'girlfriendOnly') => {
    setTab(next)
    tabsRef.current?.scrollIntoView({ block: 'start', behavior: 'smooth' })
  }, [])
  const [isFollowing, setIsFollowing] = useState(false)
  const [followBurst, setFollowBurst] = useState(0)
  const [cardFace, setCardFace] = useState<'photo' | 'intro' | null>(null)
  const [viewerIndex, setViewerIndex] = useState<number | null>(null)
  const [showMenu, setShowMenu] = useState(false)
  const [showReport, setShowReport] = useState(false)
  const [showBlockConfirm, setShowBlockConfirm] = useState(false)
  const profileDrag = useDragScroll<HTMLDivElement>('y')

  // 첫 렌더의 캐시가 비어 있어도 서버가 알려준 최신 단계로 즉시 판정한다.
  // 3단계까지 클리어했으면 스테이지 선택을 건너뛰고 바로 통화한다.
  const effectiveStage = Math.max(stage ?? 0, detail?.stage ?? 0)
  const girlfriendStage = useGirlfriendStage()
  const isGirlfriend = effectiveStage >= girlfriendStage

  // 통화 1회 비용은 서버 app_config(price.call_credit_cost)가 원본이다.
  const callCreditCost = usePrice('call_credit_cost')
  // 해외 무료 접속자에게는 통화 비용 표시를 감춘다.
  const freeAccess = useFreeAccess()

  /* ------------------------------ 로드 ------------------------------ */

  useEffect(() => {
    if (numericId === null) {
      setProfileState('notFound')
      return
    }
    setProfileState('loading')
    const controller = new AbortController()
    void characterApi
      .profile(numericId, controller.signal)
      .then((profile) => {
        setDetail(profile)
        setIsFollowing(profile.is_following === true)
        setProfileState('ready')
        // 이 캐릭터의 단계를 서버 값으로 맞춘다. 잠금·뱃지·고백 버튼이 이걸 본다.
        if (profile.stage !== undefined) applyStage(characterId, profile.stage)
      })
      .catch((error: unknown) => {
        // 화면을 떠나며 취소한 요청은 실패가 아니다.
        if (controller.signal.aborted) return
        setProfileState(error instanceof ApiError ? classifyProfileFailure(error.status, error.code) : 'error')
      })
    return () => controller.abort()
  }, [numericId, characterId, applyStage, reloadKey])

  useEffect(() => {
    if (numericId === null) {
      setLoadingPosts(false)
      return
    }
    setLoadingPosts(true)
    const controller = new AbortController()
    void galleryApi
      .fetch(numericId, 30, controller.signal)
      .then(setPosts)
      .catch(() => setPosts([]))
      .finally(() => setLoadingPosts(false))
    return () => controller.abort()
  }, [numericId, reloadKey])

  /* ------------------------------ 파생 ------------------------------ */

  // 시각이 없는 항목은 뒤로 보낸다. 앞에 두면 서버가 값을 안 준 것들이 최신인 척 맨 위를 차지한다.
  const openTiles = useMemo<Tile[]>(
    () =>
      posts
        .filter((post) => !isGirlfriendOnly(post))
        .map(toTile)
        .sort((a, b) => compareByRecency(a.createdAt, b.createdAt)),
    [posts],
  )

  const lockedTiles = useMemo<Tile[]>(
    () =>
      posts
        .filter(isGirlfriendOnly)
        .map(toTile)
        .sort((a, b) => compareByRecency(a.createdAt, b.createdAt)),
    [posts],
  )

  /** 서버가 준비됐다고 한 캐릭터만 통화를 연다. 응답이 오기 전에는 열어 둔다 —
   * 잠깐 눌러도 서버가 다시 막으므로, 깜빡였다 열리는 쪽이 거슬린다. */
  const callEnabled = detail?.call_enabled ?? true

  const subtitle = useMemo(() => {
    if (!detail) return null
    const parts = [detail.age ? (locale === 'ko-KR' ? `${detail.age}세` : locale === 'ja-JP' ? `${detail.age}歳` : locale === 'hi-IN' ? `उम्र ${detail.age} वर्ष` : locale === 'es-ES' ? `${detail.age} años` : `Age ${detail.age}`) : null, detail.job].filter(
      (part): part is string => Boolean(part && part.length > 0),
    )
    return parts.length > 0 ? parts.join(' · ') : null
  }, [detail, locale])

  const name = detail?.name ?? ''

  /* ----------------------------- 상호작용 ---------------------------- */

  const toggleFollow = useCallback(
    (wantsFollow?: boolean) => {
      if (numericId === null) return
      const next = wantsFollow ?? !isFollowing
      if (next === isFollowing) {
        setFollowBurst((value) => value + 1)
        return
      }
      setIsFollowing(next)
      if (next) setFollowBurst((value) => value + 1)
      void characterApi.setFollowed(numericId, next).then((ok) => {
        if (!ok) setIsFollowing(!next)
      })
    },
    [isFollowing, numericId],
  )

  const { isAdultLocked, requestAdultVerification } = useAdultLock()

  /** 뷰어에 들어가는 목록 — 잠긴 게시물은 뺀다. 옆으로 넘겨서 닿는 길까지 막는다. */
  const viewablePosts = useMemo(
    () => posts.filter((post) => !isAdultLocked(post.audience_rating) && hasViewableMedia(post)),
    [posts, isAdultLocked],
  )

  /** 구매 시트를 띄운 글. 아직 안 산 "너에게만" 글을 누르면 여기로 온다. */
  const [purchasePost, setPurchasePost] = useState<GalleryPost | null>(null)
  /** 여자친구가 되기 전에 누른, 살 수도 없는 "너에게만" 글 — 여는 조건과 관계 올리는 길을 안내한다. */
  const [gatePost, setGatePost] = useState<GalleryPost | null>(null)

  /**
   * 여자친구 전이라 아직 못 여는 "너에게만" 글인가. 탭에는 흐린 미리보기로 보인다.
   *
   * 웹(2026-10-07)은 유료 "너에게만" 글을 여자친구가 아니어도 **사면 열리게** 한다 — 서버가 단계 없이
   * 상품을 준다. 그래서 상품이 붙은 글(구매 시트로 간다)과 이미 원본을 받은 글(산 글)은 여기서 뺀다.
   * 남는 것은 상품도 원본도 없는 글(무료 "너에게만" 글)뿐이다.
   */
  const isGirlfriendGated = (post: GalleryPost) =>
    !isGirlfriend && isGirlfriendOnly(post) && !paidOfferOf(post) && !hasViewableMedia(post)
  const gatedCount = lockedTiles.filter((tile) => isGirlfriendGated(tile.post)).length

  const openTile = (tile: Tile) => {
    // 인증 전의 성인 게시물은 뷰어 대신 성인인증으로 — 원본 열람은 서버도 막는다.
    if (isAdultLocked(tile.post.audience_rating)) {
      requestAdultVerification()
      return
    }
    // 여자친구 전이고 살 수도 없는 글 — 여는 조건(관계)을 알려 준다.
    if (isGirlfriendGated(tile.post)) {
      setGatePost(tile.post)
      return
    }
    // 아직 안 산 유료 글 — 여자친구 전이어도(웹) 무엇을 얼마에 사는지 보여 준다.
    if (paidOfferOf(tile.post)) {
      setPurchasePost(tile.post)
      return
    }
    const index = viewablePosts.findIndex((post) => post.id === tile.post.id)
    // 원본을 못 받은 글(아직 안 산 "너에게만" 글)은 열 것이 없다. 엉뚱한 글을 대신 열지 않는다.
    if (index < 0) return
    setViewerIndex(index)
  }

  /** 차단하면 이 캐릭터의 콘텐츠와 대화가 더 이상 보이지 않는다 — 프로필도 나간다(iOS onBack). */
  const block = async () => {
    setShowBlockConfirm(false)
    if (numericId === null) return
    if (await moderationApi.block(numericId)) safeBack()
  }

  const tiles = tab === 'all' ? openTiles : lockedTiles

  if (profileState !== 'loading' && profileState !== 'ready') {
    const isError = profileState === 'error'
    const view = PROFILE_FAILURE_VIEWS[profileState]
    return (
      <div className="profile">
        <div className="profile__page-back">
          <BackCircleButton />
        </div>
        <div className="profile__status" role={isError ? 'alert' : undefined}>
          <Icon name={view.icon} size={30} />
          <h1 className="profile__status-title">{t(view.title)}</h1>
          <p className="profile__status-body">{t(view.body)}</p>
          <button
            type="button"
            className="profile__status-action pressable"
            onClick={() => {
              if (isError) setReloadKey((value) => value + 1)
              else if (profileState === 'identityRequired') navigate('/identity-verification')
              else if (profileState === 'selfDeclareRequired') {
                useAudienceStore.getState().openGatePrompt('self_declare')
              }
              else navigate('/explore', { replace: true })
            }}
          >
            {t(view.action)}
          </button>
        </div>
      </div>
    )
  }

  return (
    <div className="profile">
      <div className="profile__page-back">
        <BackCircleButton />
      </div>
      <div className="profile__page-actions">
        <button type="button" className="icon-btn" aria-label={t('더보기')} onClick={() => setShowMenu(true)}>
          <Icon name="more_horiz" size={18} bold />
        </button>
      </div>
      <div className="profile__scroll" {...profileDrag}>
        <header className="profile__page-head">
          <div className="profile__page-title">
            <p className="profile__eyebrow">CHARACTER PROFILE</p>
            <h1 className="truncate">{name}</h1>
            {subtitle && <p className="profile__page-subtitle truncate">{subtitle}</p>}
          </div>
        </header>

        {/* ---------- 캐릭터 요약 ---------- */}
        <section className="profile__overview">
          <button
            type="button"
            className="profile__portrait"
            aria-label={locale === 'ko-KR' ? `${name} 프로필 카드 보기` : locale === 'ja-JP' ? `${name}のプロフィールカードを見る` : locale === 'hi-IN' ? `${name} का प्रोफ़ाइल कार्ड देखें` : locale === 'es-ES' ? `Ver la tarjeta de perfil de ${name}` : `View ${name}'s profile card`}
            aria-haspopup="dialog"
            aria-expanded={cardFace !== null}
            disabled={!detail}
            onClick={() => setCardFace('photo')}
          >
            {detail?.profile_photo_url ? (
              <img src={detail.profile_photo_url} alt="" />
            ) : (
              <span className="profile__cover-blank" />
            )}
            <span className="profile__portrait-shade" />
            {isGirlfriend && (
              <span className="profile__portrait-badge">
                <Icon name="favorite" size={11} filled bold />
                {t('여자친구')}
              </span>
            )}
            <span className="profile__portrait-hint">
              {t('프로필 카드 보기')}
              <Icon name="open_in_full" size={16} />
            </span>
          </button>

          <div className="profile__details">
            <h2 className="profile__display-name truncate">{name}</h2>
            {subtitle && <p className="profile__subtitle truncate">{subtitle}</p>}
            {detail?.description && <p className="profile__description">{detail.description}</p>}

            <div className="profile__heading-actions">
              <button
                type="button"
                className={`profile__heart${isFollowing ? ' is-on' : ''}`}
                aria-label={t(isFollowing ? '관심 해제' : '관심 등록')}
                onClick={() => toggleFollow()}
              >
                <Icon name="favorite" size={16} filled={isFollowing} bold />
                <span>{t(isFollowing ? '관심 중' : '관심')}</span>
              </button>
              <button
                type="button"
                className="profile__intro"
                aria-haspopup="dialog"
                aria-expanded={cardFace !== null}
                onClick={() => setCardFace('intro')}
              >
                <Icon name="auto_awesome" size={15} filled />
                <span>{t('프로필 소개')}</span>
              </button>
              {/* 텍스트 채팅은 앱 전용이다(웹은 서버도 403 TEXT_CHAT_DISABLED) — 누르면 앱 사전신청으로 간다. */}
              <button
                type="button"
                className="profile__chat"
                aria-label={t('앱에서 채팅하기')}
                onClick={() => navigate(appOnlyPreregisterPath('chat'))}
              >
                <Icon name="chat_bubble" size={14} filled />
                <span>{t('채팅')}</span>
              </button>
            </div>

            <div className={`profile__call-card${isGirlfriend ? ' is-gf' : ''}`}>
              {!isGirlfriend && <StageLadder stage={effectiveStage} options={detail?.stages} />}
              <button
                type="button"
                className="profile__call-cta pressable"
                disabled={!callEnabled}
                onClick={() => {
                  // 아직 여자친구 단계가 아니면 프로필을 다시 조회하지 않고
                  // 곧바로 단계 선택 화면으로 들어간다. 기존에는 여기서
                  // openVideoCall이 동일한 프로필을 한 번 더 조회하다 실패하면
                  // 버튼이 아무 반응 없는 것처럼 보였다.
                  if (!isGirlfriend) {
                    navigate(`/call/${characterId}/stage`)
                    return
                  }
                  void openVideoCall(navigate, characterId)
                }}
              >
                <span className="profile__call-icon">
                  <Icon
                    name={!callEnabled ? 'videocam_off' : isGirlfriend ? 'videocam' : 'favorite'}
                    size={17}
                    filled
                  />
                </span>
                <span className="profile__call-copy">
                  <strong>
                    {t(isGirlfriend
                      ? '여자친구와 통화하기'
                      : callEnabled
                        ? '여자친구 만들기'
                        : '통화 준비 중')}
                  </strong>
                  <small>{t(isGirlfriend ? '지금 영상 통화를 시작해요' : '통화하며 관계를 이어가세요')}</small>
                </span>
                {callEnabled && !freeAccess && (
                  <span className="profile__cost">
                    <Icon name="diamond" size={10} filled />
                    {callCreditCost}
                  </span>
                )}
              </button>
            </div>
          </div>
        </section>

        {/* ---------- 게시물 ---------- */}
        <section className="profile__feed">
          <div className="profile__tabs" ref={tabsRef}>
            <FeedTabButton
              active={tab === 'all'}
              icon="grid_view"
              title={t('게시물')}
              count={openTiles.length}
              onClick={() => selectTab('all')}
            />
            <FeedTabButton
              active={tab === 'girlfriendOnly'}
              icon={isGirlfriend ? 'favorite' : 'lock'}
              title={t(GIRLFRIEND_ONLY_TITLE)}
              count={lockedTiles.length}
              onClick={() => selectTab('girlfriendOnly')}
            />
          </div>

          <div className="profile__feed-body">
            {tab === 'girlfriendOnly' && gatedCount > 0 && (
              // 여자친구 전에도 무엇이 기다리는지는 보인다 — 아래 격자는 흐린 미리보기다.
              // 살 수 있는 글은 칸의 가격 칩이 말해 준다. 이 줄은 관계로만 열리는 글의 수만 센다.
              <div className="profile__gf-banner">
                <span className="profile__gf-banner-icon">
                  <Icon name="lock" size={15} filled bold />
                </span>
                <span className="profile__gf-banner-copy">
                  <strong>
                    {locale === 'ko-KR' ? '여자친구 전용 게시물이에요' : locale === 'ja-JP' ? '恋人限定の投稿です' : locale === 'hi-IN' ? 'ये सिर्फ़ गर्लफ्रेंड के लिए पोस्ट हैं' : locale === 'es-ES' ? 'Publicaciones solo para su novia' : 'Girlfriend-only posts'}
                  </strong>
                  <small>
                    {locale === 'ko-KR' ? `여자친구가 되면 ${gatedCount}개를 볼 수 있어요` : locale === 'ja-JP' ? `恋人になると${gatedCount}件見られます` : locale === 'hi-IN' ? `गर्लफ्रेंड बनने पर ${gatedCount} पोस्ट देख सकेंगे` : locale === 'es-ES' ? `Sé su novia para ver ${gatedCount} publicaciones` : `Become her girlfriend to see ${gatedCount} posts`}
                  </small>
                </span>
                {callEnabled && (
                  <button
                    type="button"
                    className="profile__gf-banner-cta pressable"
                    onClick={() => navigate(`/call/${characterId}/stage`)}
                  >
                    {locale === 'ko-KR' ? '통화하기' : locale === 'ja-JP' ? '通話する' : locale === 'hi-IN' ? 'कॉल करें' : locale === 'es-ES' ? 'Llamar' : 'Call'}
                  </button>
                )}
              </div>
            )}
            {tab === 'girlfriendOnly' && !isGirlfriend && lockedTiles.length === 0 && !loadingPosts ? (
              <div className="profile__locked">
                <Icon name="lock" size={26} filled />
                <p className="profile__locked-title">
                  {locale === 'ko-KR' ? `여자친구가 되면 ${GIRLFRIEND_ONLY_TITLE} 보여줄게` : locale === 'ja-JP' ? '恋人になると限定投稿を見られます' : locale === 'hi-IN' ? 'इन पोस्ट को खोलने के लिए कपल बनें' : locale === 'es-ES' ? 'Sean pareja para desbloquear estas publicaciones' : 'Become a couple to unlock these posts'}
                </p>
                <p className="profile__locked-sub">
                  {lockedTiles.length === 0
                    ? t('통화로 관계를 올려보세요')
                    : locale === 'ko-KR' ? `${lockedTiles.length}개가 기다리고 있어요` : locale === 'ja-JP' ? `${lockedTiles.length}件の投稿が待っています` : locale === 'hi-IN' ? `${lockedTiles.length} पोस्ट आपका इंतज़ार कर रहे हैं` : locale === 'es-ES' ? `${lockedTiles.length} publicaciones te esperan` : `${lockedTiles.length} posts are waiting`}
                </p>
              </div>
            ) : loadingPosts && tiles.length === 0 ? (
              // 숏츠 로딩은 이 탭을 좌우하지 않는다 — 게시물만 띄우므로 게시물만 기다린다.
              <div className="spinner spinner--page" />
            ) : tiles.length === 0 ? (
              <div className="profile__empty">
                <Icon name={tab === 'all' ? 'photo_library' : 'heart_broken'} size={26} />
                <span>
                  {tab === 'all'
                    ? t('아직 올라온 게시물이 없어요')
                    : locale === 'ko-KR' ? `아직 ${GIRLFRIEND_ONLY_TITLE} 보여준 게 없어요` : locale === 'ja-JP' ? '限定投稿はまだありません' : locale === 'hi-IN' ? 'अभी कोई खास पोस्ट नहीं है' : locale === 'es-ES' ? 'Aún no hay publicaciones exclusivas' : 'No exclusive posts yet'}
                </span>
              </div>
            ) : (
              <div className="profile__grid">
                {tiles.map((tile, index) => (
                  <button
                    key={tile.id}
                    type="button"
                    className={`profile__tile${isGirlfriendGated(tile.post) ? ' is-gf-locked' : ''}`}
                    aria-label={`${name} · ${t('게시물')} ${index + 1}${isAdultLocked(tile.post.audience_rating) ? ` · ${t('본인인증')}` : ''}${isGirlfriendGated(tile.post) ? ` · ${t(GIRLFRIEND_ONLY_TITLE)}` : ''}`}
                    onClick={() => openTile(tile)}
                  >
                    {/* 영상 게시글은 대표 프레임 한 장만 뽑아 캐시한다 — 재생기를 세우지 않는다(iOS thumbnail). */}
                    {(() => {
                      const first = galleryThumbnail(tile.post)
                      return first?.isVideo ? (
                        <VideoThumbnail thumbnailUrl={null} videoUrl={first.url} hue={(Math.abs(tile.post.id) % 12) / 12} />
                      ) : (
                        <VideoThumbnail thumbnailUrl={first?.url ?? null} videoUrl={null} hue={(Math.abs(tile.post.id) % 12) / 12} />
                      )
                    })()}
                    {tile.isVideo && !isAdultLocked(tile.post.audience_rating) && !isGirlfriendGated(tile.post) && (
                      <Icon name="play_arrow" size={11} filled bold className="profile__tile-play" />
                    )}
                    {isAdultLocked(tile.post.audience_rating) && <AdultLockOverlay compact />}
                    {!isAdultLocked(tile.post.audience_rating) && (() => {
                      const offer = paidOfferOf(tile.post)
                      return offer ? <PaidLockOverlay price={offer.price} compact /> : null
                    })()}
                    {!isAdultLocked(tile.post.audience_rating) && isGirlfriendGated(tile.post) && (
                      // 자물쇠 + "여자친구 전용". 클릭은 타일 버튼이 받는다.
                      <div className="profile__gf-lock" aria-hidden="true">
                        <span className="profile__gf-lock-badge">
                          <Icon name="lock" size={14} filled bold />
                        </span>
                        <span className="profile__gf-lock-label">
                          <Icon name="favorite" size={9} filled />
                          {locale === 'ko-KR' ? '여자친구 전용' : locale === 'ja-JP' ? '恋人限定' : locale === 'hi-IN' ? 'गर्लफ्रेंड ओनली' : locale === 'es-ES' ? 'Solo para su novia' : 'Girlfriend only'}
                        </span>
                      </div>
                    )}
                  </button>
                ))}
              </div>
            )}
          </div>
        </section>
      </div>

      <Sheet open={showMenu} onClose={() => setShowMenu(false)} detent="auto" tone="dark">
        <div className="profile__menu">
          <button
            type="button"
            className="profile__menu-row"
            onClick={() => {
              setShowMenu(false)
              setShowReport(true)
            }}
          >
            <Icon name="report" size={16} filled bold />
            {t('신고하기')}
          </button>
          <button
            type="button"
            className="profile__menu-row"
            onClick={() => {
              setShowMenu(false)
              setShowBlockConfirm(true)
            }}
          >
            <Icon name="back_hand" size={16} filled bold />{t('이 캐릭터 차단')}
          </button>
        </div>
      </Sheet>
      <ReportSheet
        open={showReport}
        target="character"
        targetId={numericId ?? 0}
        onClose={() => setShowReport(false)}
      />
      <BlockConfirmDialog
        open={showBlockConfirm}
        characterName={name}
        onConfirm={() => void block()}
        onCancel={() => setShowBlockConfirm(false)}
      />

      <HeartBurst trigger={followBurst} />

      {cardFace !== null && (
        <ProfileFlipCard
          name={name}
          subtitle={subtitle}
          description={detail?.description ?? ''}
          photoUrl={detail?.profile_photo_url ?? null}
          facts={profileFacts(detail)}
          tmiItems={profileTmiItems(detail)}
          initialFace={cardFace}
          onClose={() => setCardFace(null)}
        />
      )}

      <PaidContentSheet
        open={purchasePost !== null}
        offer={purchasePost ? paidOfferOf(purchasePost) : null}
        previewUrl={purchasePost?.thumb_urls?.[0] ?? null}
        characterName={name}
        characterPhotoUrl={detail?.profile_photo_url ?? null}
        isVideo={purchasePost?.media_types?.[0] === 'video'}
        onClose={() => setPurchasePost(null)}
        onPurchased={() => {
          setPurchasePost(null)
          // 산 글의 원본 주소를 다시 받는다 — 숏츠와 같은 권한이라 숏츠 쪽도 같이 열린다.
          setReloadKey((value) => value + 1)
        }}
      />

      <GirlfriendGateSheet
        open={gatePost !== null}
        previewUrl={gatePost?.thumb_urls?.[0] ?? null}
        callEnabled={callEnabled}
        onClose={() => setGatePost(null)}
        onStartCall={() => {
          setGatePost(null)
          navigate(`/call/${characterId}/stage`)
        }}
      />

      {viewerIndex !== null && (
        <GalleryViewer
          posts={viewablePosts}
          startIndex={viewerIndex}
          onClose={() => setViewerIndex(null)}
        />
      )}
    </div>
  )
}

/* ----------------------------- 부품 ----------------------------- */

function FeedTabButton({
  active,
  icon,
  title,
  count,
  onClick,
}: {
  active: boolean
  icon: string
  title: string
  count: number
  onClick: () => void
}) {
  return (
    <button type="button" className={`profile__tab${active ? ' is-on' : ''}`} onClick={onClick}>
      <span className="profile__tab-label">
        <Icon name={icon} size={12} filled bold />
        {title}
        {/* 0 은 적지 않는다. 빈 자리에 '0' 을 달아 두면 고장처럼 읽힌다. */}
        {count > 0 && <span className="profile__tab-count">{count}</span>}
      </span>
      <span className="profile__tab-underline" />
    </button>
  )
}

/**
 * 3단계 사다리. 지나온 단계는 채워지고 마지막 칸은 채팅 해금 지점이라 말풍선이 붙는다.
 * 진행 중인 단계까지 색이 차되, 체크는 '끝낸' 단계에만 붙는다(iOS 와 같은 규칙).
 */
function StageLadder({ stage, options }: { stage: number | null; options: CallStageOption[] | undefined }) {
  const current = stage ?? 0
  // 이름표는 서버 카탈로그(stages[].label)가 원본, 없으면 로컬 STAGE_NAMES.
  const steps = useMemo(() => relationshipStageLabels(options), [options])
  return (
    <div className="stage-ladder">
      {steps.map(({ index: step, label }, offset) => {
        const reached = step <= current
        const completed = step < current
        const isCurrent = step === current
        return (
          <div key={step} className="stage-ladder__step">
            {offset < steps.length - 1 && (
              <span
                className={`stage-ladder__line${step < current ? ' is-on' : ''}`}
              />
            )}
            <span className={`stage-ladder__dot${reached ? ' is-on' : ''}${isCurrent ? ' is-current' : ''}`}>
              {completed ? <Icon name="check" size={11} bold color="#fff" /> : <strong>{step}</strong>}
            </span>
            <span className={`stage-ladder__label${reached ? ' is-on' : ''}`}>{label}</span>
          </div>
        )
      })}
    </div>
  )
}

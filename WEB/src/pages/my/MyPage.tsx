import { useCallback, useEffect, useMemo, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { LikedMediaViewer, type LikedMediaItem } from './LikedMediaViewer'
import { RechargeSheet } from './RechargeSheet'
import { AttendanceCard } from './AttendanceCard'
import { OfferwallEntry } from './OfferwallEntry'
import { preregisterOffer } from '../../domain/preregisterOffer'
import { Avatar } from '../../components/Avatar'
import { Icon } from '../../components/Icon'
import { conversationApi } from '../../api/conversationApi'
import { followApi } from '../../api/followApi'
import { identityVerificationApi, type IdentityVerificationResult } from '../../api/identityVerificationApi'
import { likesApi } from '../../api/likesApi'
import { memberApi } from '../../api/memberApi'
import type { LikedGalleryMedia, LikedShort, MemberMe } from '../../api/types'
import { SupportSheet } from './SupportSheet'
import { settingsMenuItems } from '../../config/sampleData'
import { PAYMENTS_ENABLED, SUBSCRIPTIONS_ENABLED } from '../../config/constants'
import { formatNumber } from '../../domain/korean'
import { mergeInterested, type InterestedCharacter } from '../../domain/interestedCharacters'
import { GuestGate } from '../../components/GuestGate'
import { useDragScroll } from '../../hooks/useDragScroll'
import { useAuthStore } from '../../stores/authStore'
import { morningCallTotalLabel, useMorningCallStore } from '../../stores/morningCallStore'
import { appOnlyPreregisterPath } from '../../domain/appOnlyFeature'
import { useGirlfriendStage, useRemoteConfigStore } from '../../stores/remoteConfigStore'
import { useStageStore } from '../../stores/stageStore'
import { useFreeAccess } from '../../stores/pricingStore'
import { useLocale } from '../../i18n/LocaleProvider'
import './MyPage.css'

/**
 * MY 탭. iOS `SettingsView` 대응.
 *
 * 크레딧 잔액은 `/members/me` 가 유일한 출처다 — 별도 credits API 는 iOS 도 안 쓴다.
 * 멤버십 배너 문구·가격은 서버 app_config 가 원본이고, 결제 주문·검증은 paymentApi가 맡는다.
 * PAYMENTS_ENABLED는 PG 장애·심사 중 결제 진입점을 한 번에 감추는 긴급 중단 스위치다.
 *
 * 게스트에게는 이 탭에 보여 줄 것이 없다. 좋아요·관심 캐릭터·멤버십은 전부 계정에 매달린
 * 것이라, 빈 목록을 늘어놓으면 기능이 고장난 것처럼 보인다. 대신 왜 비어 있는지와 무엇을
 * 하면 되는지만 한가운데에 둔다(iOS guestGate) — 그리고 `/members/me`·`/likes/*`·`/following`
 * 을 아예 부르지 않는다.
 */
export default function MyPage() {
  const { t } = useLocale()
  const authStatus = useAuthStore((state) => state.status)
  if (authStatus === 'guest') {
    return (
      <GuestGate
        variant="panel"
        title={t('my.guestTitle')}
        body={t('my.guestBody')}
      />
    )
  }
  return <MemberBody />
}

function MemberBody() {
  const { t } = useLocale()
  const navigate = useNavigate()
  const likedShortsDrag = useDragScroll<HTMLDivElement>('x')
  const likedGalleryDrag = useDragScroll<HTMLDivElement>('x')

  const authStatus = useAuthStore((state) => state.status)
  const member = useAuthStore((state) => state.member)
  const applyStages = useStageStore((state) => state.apply)
  const stages = useStageStore((state) => state.stages)
  const girlfriendStage = useGirlfriendStage()
  // 해외 무료 접속자: 크레딧 잔액·충전·결제 내역을 감춘다(크레딧이 드는 것이 없다).
  const freeAccess = useFreeAccess()
  const paymentsVisible = PAYMENTS_ENABLED && !freeAccess
  const schedules = useMorningCallStore((state) => state.schedules)
  const refreshMorningCalls = useMorningCallStore((state) => state.refresh)
  useEffect(() => { void refreshMorningCalls() }, [refreshMorningCalls])

  const [me, setMe] = useState<MemberMe | null>(null)
  /** null 은 아직 모름. 모르는 동안은 카드를 그리지 않는다 — 인증한 사람에게 "하세요"가 깜빡이면 안 된다. */
  const [identity, setIdentity] = useState<IdentityVerificationResult | null>(null)
  const [creditBalance, setCreditBalance] = useState(0)
  const [interested, setInterested] = useState<InterestedCharacter[]>([])
  const [likedShorts, setLikedShorts] = useState<LikedShort[]>([])
  const [likedGallery, setLikedGallery] = useState<LikedGalleryMedia[]>([])
  // 특가 창에서 상품을 고르고 온 사람은 그 결제 화면부터 본다. 처음 그릴 때 한 번만 읽는다 —
  // 닫은 뒤에 이 화면을 다시 그릴 때마다 시트가 튀어나오면 안 된다.
  const [offerPackageId, setOfferPackageId] = useState<number | null>(() =>
    PAYMENTS_ENABLED ? preregisterOffer.activeClaim() : null,
  )
  const [showRecharge, setShowRecharge] = useState(() => offerPackageId !== null)
  const [showSupport, setShowSupport] = useState(false)
  const [viewer, setViewer] = useState<{ items: LikedMediaItem[]; index: number } | null>(null)

  // 모닝콜 가격은 원격 설정이라 값이 바뀌면 다시 계산되도록 values 를 구독한다.
  useRemoteConfigStore((state) => state.values)

  /* ------------------------------ 로드 ------------------------------ */

  useEffect(() => {
    const controller = new AbortController()
    void memberApi
      .me(controller.signal)
      .then((profile) => {
        setMe(profile)
        setCreditBalance(profile.credit_balance)
      })
      .catch(() => {
        // 실패하면 잔액이 0 으로 남는다 — 정말 0 인 것과 구분이 안 된다.
      })
    return () => controller.abort()
  }, [])

  // 본인인증은 결제와 성인 콘텐츠의 관문이라 MY 맨 위에 둔다. 설정 메뉴 안에만 있으면
  // 결제 직전에야 "인증이 필요하다"는 말을 처음 듣게 된다.
  useEffect(() => {
    const controller = new AbortController()
    void identityVerificationApi
      .me(controller.signal)
      .then(setIdentity)
      .catch(() => {
        // 못 읽으면 카드를 그리지 않는다. 결제·성인 콘텐츠는 서버가 어차피 다시 막는다.
      })
    return () => controller.abort()
  }, [])

  useEffect(() => {
    const controller = new AbortController()
    void Promise.all([
      followApi.following(controller.signal).catch(() => []),
      conversationApi.list(controller.signal).catch(() => []),
    ]).then(([followRows, talkRows]) => {
      const merged = mergeInterested(followRows, talkRows)
      setInterested(merged.characters)
      applyStages(merged.stages)


    })
    return () => controller.abort()
  }, [applyStages])

  useEffect(() => {
    const controller = new AbortController()
    void likesApi
      .shorts(controller.signal)
      .then(setLikedShorts)
      .catch(() => setLikedShorts([]))
    void likesApi
      .gallery(controller.signal)
      .then(setLikedGallery)
      .catch(() => setLikedGallery([]))
    return () => controller.abort()
  }, [])

  /* ------------------------------ 파생 ------------------------------ */

  const girlfriends = useMemo(
    () => interested.filter((character) => stages[character.id] === girlfriendStage),
    [interested, stages, girlfriendStage],
  )
  const others = useMemo(
    () => interested.filter((character) => stages[character.id] !== girlfriendStage),
    [interested, stages, girlfriendStage],
  )
  const activeMorningCalls = useMemo(
    () => girlfriends.filter((character) => schedules[character.id]).length,
    [girlfriends, schedules],
  )

  const displayName = useMemo(() => {
    if (authStatus === 'guest') return t('common.guest')
    const nickname = me?.nickname ?? member?.nickname
    if (nickname && nickname.length > 0) return nickname
    const email = me?.email ?? member?.email
    if (email && email.length > 0) return email.split('@')[0]
    return t('my.defaultName')
  }, [authStatus, me, member, t])

  const displayHandle = useMemo(() => {
    if (authStatus === 'guest') return t('my.guestSubtitle')
    const email = me?.email ?? member?.email
    return email && email.length > 0 ? email : '@user'
  }, [authStatus, me, member, t])

  const openShortsViewer = useCallback(
    (index: number) => {
      setViewer({
        items: likedShorts.map((item) => ({
          id: `short-${item.id}`,
          url: item.thumb_url,
          full: item.thumb_url,
          isVideo: true,
          title: item.character_name,
        })),
        index,
      })
    },
    [likedShorts],
  )

  const openGalleryViewer = useCallback(
    (index: number) => {
      setViewer({
        items: likedGallery.map((item) => ({
          id: `${item.gallery_id}-${item.thumb_url ?? item.url ?? ''}`,
          url: item.thumb_url,
          full: item.url,
          isVideo: item.is_video,
          title: null,
        })),
        index,
      })
    },
    [likedGallery],
  )

  return (
    <div className="my">
      {/* ---------- 헤더 ---------- */}
      <header className="my__header">
        <Avatar name={displayName} size={56} ring="border" />
        <div className="my__id">
          <span className="my__name truncate">{displayName}</span>
          <span className="my__handle truncate">{displayHandle}</span>
        </div>
        <div className="spacer" />
        {!freeAccess && (
          <button
            type="button"
            className="my__credit"
            onClick={() => {
              if (!PAYMENTS_ENABLED) return
              setShowRecharge(true)
            }}
          >
            <Icon name="bolt" size={12} filled bold color="#ff9f43" />
            {formatNumber(creditBalance)}
          </button>
        )}
        <button
          type="button"
          className="my__gear"
          aria-label={t('common.settings')}
          onClick={() => navigate('/my/settings')}
        >
          <Icon name="settings" size={16} bold />
        </button>
      </header>

      {/* ---------- 출석 보상 — 크레딧 바로 아래. 꺼졌거나 못 읽으면 그리지 않는다 ---------- */}
      <AttendanceCard onBalance={setCreditBalance} />

      {/* ---------- 무료 크레딧 충전소 — 서버가 충전소를 내려줄 때만. 크레딧을 감춘 무료 접속자에게는 없다 ---------- */}
      {!freeAccess && <OfferwallEntry />}

      {/* ---------- 본인인증 ---------- */}
      {identity?.viewer_country === 'KR' && !identity.verified && (
        <button
          type="button"
          className="my__identity"
          onClick={() => navigate('/identity-verification?returnTo=/my')}
        >
          <span className="my__membership-icon">
            <Icon name="verified_user" size={20} filled bold />
          </span>
          <span className="my__membership-text">
            <strong>{t('my.identityPrompt')}</strong>
            <span>{t('my.identityPromptSub')}</span>
          </span>
          <Icon name="chevron_right" size={14} bold />
        </button>
      )}
      {identity?.verified && (
        <div className="my__identity my__identity--done" role="status">
          <Icon name="verified_user" size={16} filled bold />
          <span>{t('my.identityVerified')}</span>
        </div>
      )}

      {/* ---------- 멤버십 ---------- */}
      {SUBSCRIPTIONS_ENABLED && (
        <button type="button" className="my__membership" onClick={() => navigate('/my/plans')}>
          <span className="my__membership-icon">
            <Icon name="workspace_premium" size={20} filled bold />
          </span>
          <span className="my__membership-text">
            <strong>{t('my.premiumMembership')}</strong>
            <span>{t('my.premiumMembershipSub')}</span>
          </span>
          <Icon name="chevron_right" size={14} bold />
        </button>
      )}

      {/* ---------- 모닝콜 ---------- */}
      <section className="my__section">
        <SectionHeader icon="wb_twilight" title={t('morningCall.title')} tint="var(--warm-orange)" />
        <button
          type="button"
          className={activeMorningCalls > 0 ? 'my__morning-summary' : 'my__morning-teaser'}
          // 모닝콜은 앱 전용이다 — 웹에서는 설정 화면 대신 앱 사전신청으로 보낸다.
          onClick={() => navigate(appOnlyPreregisterPath('morning_call'))}
        >
          {activeMorningCalls > 0 ? (
            <>
              <span className="my__morning-badge">
                <Icon name="alarm" size={16} filled bold color="var(--warm-orange)" />
              </span>
              <span className="my__morning-count">{t('my.morningCallCount', { n: activeMorningCalls })}</span>
              <div className="spacer" />
              <span className="my__morning-price">{morningCallTotalLabel(activeMorningCalls, t)}</span>
              <Icon name="chevron_right" size={13} bold color="var(--secondary-text)" />
            </>
          ) : (
            <>
              <span className="my__membership-icon">
                <Icon name="wb_twilight" size={20} filled bold />
              </span>
              <span className="my__membership-text">
                <strong>{t('morningCall.subtitle')}</strong>
                <span>{t('my.morningCallAppOnly')}</span>
              </span>
              <span className="my__morning-tag">{t('my.appOnlyTag')}</span>
            </>
          )}
        </button>
      </section>

      {/* ---------- 내 여자친구 ---------- */}
      {girlfriends.length > 0 && (
        <section className="my__section">
          <SectionHeader icon="favorite" title={t('my.girlfriends')} tint="var(--romance)" />
          <CharacterRow characters={girlfriends} stages={stages} onOpen={(id) => navigate(`/characters/${id}`)} />
        </section>
      )}

      {/* ---------- 관심있는 캐릭터 ---------- */}
      <section className="my__section">
        <SectionHeader
          icon="auto_awesome"
          title={t('my.followedCharacters')}
          tint="var(--primary-text)"
          onSeeAll={() => navigate('/following')}
        />
        {others.length === 0 ? (
          <p className="my__empty-line">{t('my.followedEmpty')}</p>
        ) : (
          <CharacterRow characters={others} stages={stages} onOpen={(id) => navigate(`/characters/${id}`)} />
        )}
      </section>

      {/* ---------- 좋아요한 숏츠 ---------- */}
      <section className="my__section">
        <SectionHeader
          icon="smart_display"
          title={t('my.likedShorts')}
          tint="var(--primary-text)"
          onSeeAll={likedShorts.length > 0 ? () => openShortsViewer(0) : undefined}
        />
        {likedShorts.length === 0 ? (
          <p className="my__empty-line">{t('my.likedShortsEmpty')}</p>
        ) : (
          <div className="my__strip" {...likedShortsDrag}>
            {likedShorts.map((item, index) => (
              <button
                key={item.id}
                type="button"
                className="my__thumb"
                onClick={() => openShortsViewer(index)}
              >
                {item.thumb_url ? <img src={item.thumb_url} alt="" loading="lazy" /> : <div className="my__thumb-blank" />}
                <Icon name="favorite" size={12} filled bold className="my__thumb-heart" />
                <Icon name="play_arrow" size={11} filled bold className="my__thumb-play" />
              </button>
            ))}
          </div>
        )}
      </section>

      {/* ---------- 좋아요한 게시물 ---------- */}
      <section className="my__section">
        <SectionHeader
          icon="favorite"
          title={t('my.likedPosts')}
          tint="var(--primary-text)"
          onSeeAll={likedGallery.length > 0 ? () => openGalleryViewer(0) : undefined}
        />
        {likedGallery.length === 0 ? (
          <p className="my__empty-line">{t('my.likedPostsEmpty')}</p>
        ) : (
          <div className="my__strip" {...likedGalleryDrag}>
            {likedGallery.map((item, index) => (
              <button
                key={`${item.gallery_id}-${item.thumb_url ?? item.url ?? index}`}
                type="button"
                className="my__thumb"
                onClick={() => openGalleryViewer(index)}
              >
                {item.thumb_url ? <img src={item.thumb_url} alt="" loading="lazy" /> : <div className="my__thumb-blank" />}
                <Icon name="favorite" size={12} filled bold className="my__thumb-heart" />
                {item.is_video && <Icon name="play_arrow" size={11} filled bold className="my__thumb-play" />}
              </button>
            ))}
          </div>
        )}
      </section>

      {/* ---------- 설정 ---------- */}
      <section className="my__section">
        <SectionHeader icon="settings" title={t('common.settings')} tint="var(--primary-text)" />
        <div className="my__menu">
          {settingsMenuItems
            .filter((item) => paymentsVisible || item.title !== 'payment.history')
            .map((item) => (
            <button
              key={item.id}
              type="button"
              className="my__menu-row"
              onClick={() => {
                // 설정 상세의 '고객센터'와 같은 화면을 연다 — 두 자리가 같은 일을 하는데 한쪽만
                // 열리면 눌러 본 사람은 고장으로 읽는다(iOS 898f5db).
                if (item.title === 'settings.contact') setShowSupport(true)
                if (item.title === 'payment.history') navigate('/my/payments')
              }}
            >
              <span className="my__menu-icon">
                <Icon name={item.icon} size={16} filled bold />
              </span>
              <span className="my__menu-text">
                <strong>{t(item.title)}</strong>
                {item.subtitle && <span className="truncate">{t(item.subtitle)}</span>}
              </span>
              <Icon name="chevron_right" size={12} bold color="var(--secondary-text)" />
            </button>
          ))}
        </div>
      </section>

      <RechargeSheet
        open={showRecharge && paymentsVisible}
        balance={creditBalance}
        offerPackageId={offerPackageId}
        onOfferUnavailable={() => {
          preregisterOffer.clearClaim()
          setOfferPackageId(null)
        }}
        onClose={() => {
          setShowRecharge(false)
          // 결제 확인 화면을 닫아도 고른 상품은 기한까지 남는다. 본인인증을 다녀올 수 있다.
          setOfferPackageId(null)
        }}
        onPurchased={() => {
          preregisterOffer.clearClaim()
          void memberApi.me().then((profile) => {
            setMe(profile)
            setCreditBalance(profile.credit_balance)
          }).catch(() => {})
        }}
      />
      <SupportSheet open={showSupport} onClose={() => setShowSupport(false)} />

      {viewer && (
        <LikedMediaViewer
          items={viewer.items}
          startIndex={viewer.index}
          onClose={() => setViewer(null)}
        />
      )}
    </div>
  )
}

/* ----------------------------- 부품 ----------------------------- */

function SectionHeader({
  icon,
  title,
  tint,
  onSeeAll,
}: {
  icon: string
  title: string
  tint: string
  onSeeAll?: () => void
}) {
  const { t } = useLocale()
  return (
    <div className="my__section-head">
      <Icon name={icon} size={14} filled bold color={tint} />
      <h2>{title}</h2>
      <div className="spacer" />
      {onSeeAll && (
        <button type="button" className="my__see-all" onClick={onSeeAll}>
          {t('common.viewAll')}
        </button>
      )}
    </div>
  )
}

function CharacterRow({
  characters,
  stages,
  onOpen,
}: {
  characters: InterestedCharacter[]
  stages: Record<string, number>
  onOpen: (id: string) => void
}) {
  const rowDrag = useDragScroll<HTMLDivElement>('x')
  const girlfriendStage = useGirlfriendStage()
  return (
    <div className="my__strip my__strip--avatars" {...rowDrag}>
      {characters.map((character) => (
        <button
          key={character.id}
          type="button"
          className="my__character"
          onClick={() => onOpen(character.id)}
        >
          <span className="my__character-avatar">
            <Avatar url={character.photoUrl} name={character.name} size={64} ring="border" />
            {stages[character.id] === girlfriendStage && (
              <span className="my__character-badge">
                <Icon name="favorite" size={9} filled bold />
              </span>
            )}
          </span>
          <span className="my__character-name truncate">{character.name}</span>
        </button>
      ))}
    </div>
  )
}

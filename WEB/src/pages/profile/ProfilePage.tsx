import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { useNavigate, useParams } from 'react-router-dom'
import { GalleryViewer } from './GalleryViewer'
import { ProfileFlipCard } from './ProfileFlipCard'
import { HeartBurst } from '../../components/HeartBurst'
import { Icon } from '../../components/Icon'
import { BackCircleButton } from '../../components/ScreenHeader'
import { VideoThumbnail } from '../../components/VideoThumbnail'
import { characterApi } from '../../api/characterApi'
import { galleryApi } from '../../api/galleryApi'
import { openVideoCall } from '../../call/openVideoCall'
import { shortsApi } from '../../api/shortsApi'
import type { CharacterProfileDetail, GalleryPost } from '../../api/types'
import { CALL_CREDIT_COST, CHAT_LOCKED_TOAST, STAGE_NAMES } from '../../config/constants'
import { compareByRecency, parseDate } from '../../domain/dates'
import { galleryThumbnail, isGirlfriendOnly } from '../../domain/galleryPost'
import { toShortItem, type ShortItem } from '../../domain/shortItem'
import { createShortsStore, registerShortsStore } from '../../stores/shortsStore'
import { useStageStore } from '../../stores/stageStore'
import { showToast } from '../../stores/toastStore'
import './ProfilePage.css'

/** 여자친구 전용 탭 이름. 탭 라벨·잠금 문구·빈 상태가 모두 이 값을 쓴다. */
const GIRLFRIEND_ONLY_TITLE = '너에게만'

/** 그리드 한 칸 — 게시글이거나 숏츠다(iOS `ProfileTile`). */
type Tile =
  | { kind: 'post'; id: string; post: GalleryPost; createdAt: Date | null; isVideo: boolean }
  | { kind: 'short'; id: string; short: ShortItem; createdAt: Date | null; isVideo: true }

/**
 * 캐릭터 프로필. iOS `ProfileView` 대응.
 *
 * 하단 그리드는 **게시글과 숏츠를 하나로 합친다.** 만드는 쪽에서는 다른 것이지만
 * 프로필을 보는 쪽에서는 '이 캐릭터가 올린 것'일 뿐이다. 탭을 넘겨야 절반이 보이는
 * 구조라 올린 게 적을수록 텅 비어 보였다. 대신 **공개 / 여자친구 전용**으로 가른다 —
 * 볼 수 있는 사람이 아예 달라서 섞으면 잠긴 것과 안 잠긴 것이 뒤엉킨다.
 */
export default function ProfilePage() {
  const { characterId = '' } = useParams()
  const navigate = useNavigate()
  const numericId = Number.parseInt(characterId, 10)

  const applyStage = useStageStore((state) => state.applyOne)
  const stage = useStageStore((state) => {
    const value = state.stages[characterId]
    return value !== undefined && value > 0 ? value : null
  })
  const isGirlfriend = stage === 3

  const [detail, setDetail] = useState<CharacterProfileDetail | null>(null)
  const [posts, setPosts] = useState<GalleryPost[]>([])
  const [shorts, setShorts] = useState<ShortItem[]>([])
  const [loadingPosts, setLoadingPosts] = useState(true)
  const [loadingShorts, setLoadingShorts] = useState(true)
  const [tab, setTab] = useState<'all' | 'girlfriendOnly'>('all')
  const [isFollowing, setIsFollowing] = useState(false)
  const [followBurst, setFollowBurst] = useState(0)
  const [showCard, setShowCard] = useState(false)
  const [viewerIndex, setViewerIndex] = useState<number | null>(null)
  const [scrolled, setScrolled] = useState(0)

  /** 이 캐릭터 것만 담은 저장소. 안 넘기면 플레이어가 전체 피드를 이어 튼다. */
  const shortsStore = useMemo(() => createShortsStore(), [])
  const storeKey = useMemo(() => `profile-${characterId}`, [characterId])
  useEffect(() => {
    registerShortsStore(storeKey, shortsStore)
  }, [storeKey, shortsStore])

  /* ------------------------------ 로드 ------------------------------ */

  useEffect(() => {
    if (!Number.isFinite(numericId)) return
    const controller = new AbortController()
    void characterApi
      .profile(numericId, controller.signal)
      .then((profile) => {
        setDetail(profile)
        setIsFollowing(profile.is_following === true)
        // 이 캐릭터의 단계를 서버 값으로 맞춘다. 잠금·뱃지·고백 버튼이 이걸 본다.
        if (profile.stage !== undefined) applyStage(characterId, profile.stage)
      })
      .catch(() => {
        /* 실패 시 폴백 유지 */
      })
    return () => controller.abort()
  }, [numericId, characterId, applyStage])

  useEffect(() => {
    if (!Number.isFinite(numericId)) {
      setLoadingPosts(false)
      return
    }
    const controller = new AbortController()
    void galleryApi
      .fetch(numericId, 30, controller.signal)
      .then(setPosts)
      .catch(() => setPosts([]))
      .finally(() => setLoadingPosts(false))
    return () => controller.abort()
  }, [numericId])

  useEffect(() => {
    if (!Number.isFinite(numericId)) {
      setLoadingShorts(false)
      return
    }
    const controller = new AbortController()
    // limit 상한(50)을 넘기면 422 를 받고도 조용히 빈 목록이 된다 — 50 을 지킨다.
    void shortsApi
      .fetch({ limit: 50, characterId: numericId }, controller.signal)
      .then((response) => {
        // 서버가 아직 character_id 를 모르면 전체 피드가 온다. 여기서 한 번 더 거른다.
        const mine = (response.shorts ?? [])
          .map(toShortItem)
          .filter((item) => item.characterId === numericId)
        setShorts(mine)
        shortsStore.getState().seed(mine)
      })
      .catch(() => setShorts([]))
      .finally(() => setLoadingShorts(false))
    return () => controller.abort()
  }, [numericId, shortsStore])

  /* ------------------------------ 파생 ------------------------------ */

  const openTiles = useMemo<Tile[]>(() => {
    // 숏츠는 공개 범위가 없다(전부 공개). 전용은 갤러리 글에서만 나온다.
    const postTiles: Tile[] = posts
      .filter((post) => !isGirlfriendOnly(post))
      .map((post) => ({
        kind: 'post',
        id: `post-${post.id}`,
        post,
        createdAt: parseDate(post.created_at),
        isVideo: galleryThumbnail(post)?.isVideo === true,
      }))
    const shortTiles: Tile[] = shorts.map((short) => ({
      kind: 'short',
      id: `short-${short.id}`,
      short,
      createdAt: short.createdAt,
      isVideo: true,
    }))
    return [...postTiles, ...shortTiles].sort((a, b) => compareByRecency(a.createdAt, b.createdAt))
  }, [posts, shorts])

  const lockedTiles = useMemo<Tile[]>(
    () =>
      posts
        .filter(isGirlfriendOnly)
        .map<Tile>((post) => ({
          kind: 'post',
          id: `post-${post.id}`,
          post,
          createdAt: parseDate(post.created_at),
          isVideo: galleryThumbnail(post)?.isVideo === true,
        }))
        .sort((a, b) => compareByRecency(a.createdAt, b.createdAt)),
    [posts],
  )

  /** 서버가 준비됐다고 한 캐릭터만 통화를 연다. 응답이 오기 전에는 열어 둔다 —
   * 잠깐 눌러도 서버가 다시 막으므로, 깜빡였다 열리는 쪽이 거슬린다. */
  const callEnabled = detail?.call_enabled ?? true

  const subtitle = useMemo(() => {
    if (!detail) return null
    const parts = [detail.age ? `${detail.age}세` : null, detail.job].filter(
      (part): part is string => Boolean(part && part.length > 0),
    )
    return parts.length > 0 ? parts.join(' · ') : null
  }, [detail])

  const name = detail?.name ?? ''

  /* ----------------------------- 상호작용 ---------------------------- */

  const toggleFollow = useCallback(
    (wantsFollow?: boolean) => {
      if (!Number.isFinite(numericId)) return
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

  const openChat = useCallback(() => {
    if (isGirlfriend) navigate(`/chat/${characterId}`)
    else showToast(CHAT_LOCKED_TOAST, 'lock')
  }, [isGirlfriend, navigate, characterId])

  /** rAF 로 스크롤 값을 모아 히어로 패럴랙스에 쓴다. 매 이벤트마다 setState 하면 렌더가 밀린다. */
  const scrollRef = useRef<HTMLDivElement | null>(null)
  const rafId = useRef<number | null>(null)
  const onScroll = useCallback(() => {
    if (rafId.current !== null) return
    rafId.current = window.requestAnimationFrame(() => {
      rafId.current = null
      setScrolled(scrollRef.current?.scrollTop ?? 0)
    })
  }, [])
  useEffect(
    () => () => {
      if (rafId.current !== null) window.cancelAnimationFrame(rafId.current)
    },
    [],
  )

  const openTile = (tile: Tile) => {
    if (tile.kind === 'short') {
      navigate(`/shorts/player?start=${tile.short.id}`, { state: { storeKey } })
      return
    }
    const index = posts.findIndex((post) => post.id === tile.post.id)
    setViewerIndex(index >= 0 ? index : 0)
  }

  const tiles = tab === 'all' ? openTiles : lockedTiles

  return (
    <div className="profile" data-theme="dark" ref={scrollRef} onScroll={onScroll}>
      {/* ---------- 히어로 ---------- */}
      <section className="profile__hero">
        <div
          className="profile__cover"
          style={{
            transform: `translateY(${-scrolled * 0.5}px)`,
          }}
        >
          {detail?.profile_photo_url ? (
            <img src={detail.profile_photo_url} alt={name} />
          ) : (
            <div className="profile__cover-blank" />
          )}
        </div>
        <div
          className="profile__cover-dim"
          style={{ opacity: Math.min(scrolled / 300, 0.8) }}
        />
        <div className="profile__cover-scrim" />

        <div className="profile__hero-body">
          <div className="profile__name-row">
            <div className="profile__name-col">
              <div className="profile__name-line">
                <h1 className="truncate">{name}</h1>
                {isGirlfriend && (
                  <span className="profile__gf-badge">
                    <Icon name="favorite" size={8} filled bold />
                    여자친구
                  </span>
                )}
              </div>
              {subtitle && <p className="profile__subtitle truncate">{subtitle}</p>}
            </div>

            <div className="spacer" />

            <button
              type="button"
              className={`profile__heart${isFollowing ? ' is-on' : ''}`}
              aria-label={isFollowing ? '좋아요 취소' : '좋아요'}
              onClick={() => toggleFollow()}
            >
              <Icon name="favorite" size={26} filled={isFollowing} bold />
            </button>

            <button
              type="button"
              className={`profile__chat${isGirlfriend ? '' : ' is-locked'}`}
              aria-label="채팅하기"
              onClick={openChat}
            >
              <Icon name="chat_bubble" size={16} filled />
              {!isGirlfriend && <span className="profile__chat-lock"><Icon name="lock" size={8} filled bold /></span>}
            </button>
          </div>

          <button type="button" className="profile__intro" onClick={() => setShowCard(true)}>
            <Icon name="badge" size={16} filled />
            <span>프로필 소개</span>
            <div className="spacer" />
            <Icon name="autorenew" size={14} />
          </button>

          <div className={`profile__call-card${isGirlfriend ? ' is-gf' : ''}`}>
            {!isGirlfriend && <StageLadder stage={stage} />}
            {/* 초록은 '기능으로서의 통화' 색이다. 여기서 거는 건 관계를 한 칸 올리려는
                시도라, 탐색 카드와 같은 장미빛을 쓴다. 준비 안 된 캐릭터는 회색으로
                눕힌다 — 감추지 않는 이유는 "곧 열린다"를 알리는 편이 낫기 때문이다. */}
            <button
              type="button"
              className="profile__call-cta"
              disabled={!callEnabled}
              onClick={() => void openVideoCall(navigate, characterId)}
            >
              <Icon
                name={!callEnabled ? 'videocam_off' : isGirlfriend ? 'videocam' : 'favorite'}
                size={16}
                filled
              />
              <span>
                {isGirlfriend
                  ? '여자친구와 통화하기'
                  : callEnabled
                    ? '여자친구 만들기'
                    : '통화 준비 중'}
              </span>
              <div className="spacer" />
              {callEnabled && (
                <span className="profile__cost">
                  <Icon name="diamond" size={10} filled />
                  {CALL_CREDIT_COST}
                </span>
              )}
            </button>
          </div>
        </div>
      </section>

      {/* 팔로우하면 하단에 추천 밴드가 열린다(iOS recommendedSection).
          추천은 아직 서버가 안 준다 — 가짜 캐릭터를 채워 넣느니 목록을 비워 둔다. */}
      {isFollowing && (
        <section className="profile__recommended">
          <span className="profile__recommended-title">
            <Icon name="auto_awesome" size={13} filled bold />
            이런 캐릭터는 어때요?
          </span>
        </section>
      )}

      {/* ---------- 게시물 ---------- */}
      <section className="profile__feed">
        <div className="profile__tabs">
          <FeedTabButton
            active={tab === 'all'}
            icon="grid_view"
            title="게시물"
            count={openTiles.length}
            onClick={() => setTab('all')}
          />
          <FeedTabButton
            active={tab === 'girlfriendOnly'}
            icon={isGirlfriend ? 'favorite' : 'lock'}
            title={GIRLFRIEND_ONLY_TITLE}
            count={lockedTiles.length}
            onClick={() => setTab('girlfriendOnly')}
          />
        </div>

        <div className="profile__feed-body">
          {tab === 'girlfriendOnly' && !isGirlfriend ? (
            <div className="profile__locked">
              <Icon name="lock" size={26} filled />
              <p className="profile__locked-title">
                여자친구가 되면 {GIRLFRIEND_ONLY_TITLE} 보여줄게
              </p>
              <p className="profile__locked-sub">
                {lockedTiles.length === 0
                  ? '통화로 관계를 올려보세요'
                  : `${lockedTiles.length}개가 기다리고 있어요`}
              </p>
            </div>
          ) : (loadingPosts || loadingShorts) && tiles.length === 0 ? (
            <div className="spinner spinner--page" />
          ) : tiles.length === 0 ? (
            <div className="profile__empty">
              <Icon name={tab === 'all' ? 'photo_library' : 'heart_broken'} size={26} />
              <span>
                {tab === 'all'
                  ? '아직 올라온 게시물이 없어요'
                  : `아직 ${GIRLFRIEND_ONLY_TITLE} 보여준 게 없어요`}
              </span>
            </div>
          ) : (
            <div className="profile__grid">
              {tiles.map((tile) => (
                <button
                  key={tile.id}
                  type="button"
                  className="profile__tile"
                  onClick={() => openTile(tile)}
                >
                  {tile.kind === 'post' ? (
                    <VideoThumbnail
                      thumbnailUrl={galleryThumbnail(tile.post)?.url ?? null}
                      videoUrl={null}
                    />
                  ) : (
                    <VideoThumbnail
                      thumbnailUrl={tile.short.thumbnailUrl}
                      videoUrl={tile.short.thumbnailUrl ? null : tile.short.videoUrl}
                      hue={tile.short.hue}
                    />
                  )}
                  {tile.isVideo && (
                    <Icon name="play_arrow" size={11} filled bold className="profile__tile-play" />
                  )}
                </button>
              ))}
            </div>
          )}
        </div>
      </section>

      <div className="profile__back">
        <BackCircleButton />
      </div>

      <HeartBurst trigger={followBurst} />

      {showCard && (
        <ProfileFlipCard
          name={name}
          description={detail?.description ?? ''}
          photoUrl={detail?.profile_photo_url ?? null}
          onClose={() => setShowCard(false)}
        />
      )}

      {viewerIndex !== null && (
        <GalleryViewer
          posts={posts}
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
function StageLadder({ stage }: { stage: number | null }) {
  const current = stage ?? 0
  return (
    <div className="stage-ladder">
      {STAGE_NAMES.map((label, offset) => {
        const step = offset + 1
        const reached = step <= current
        const completed = step < current
        return (
          <div key={label} className="stage-ladder__step">
            {step < STAGE_NAMES.length && (
              <span
                className="stage-ladder__line"
                style={{
                  background: step < current ? 'var(--call-green)' : 'rgba(255,255,255,0.18)',
                }}
              />
            )}
            <span className={`stage-ladder__dot${reached ? ' is-on' : ''}`}>
              {step === 3 ? (
                <Icon
                  name="chat_bubble"
                  size={8}
                  filled
                  bold
                  color={reached ? '#fff' : 'rgba(255,255,255,0.45)'}
                />
              ) : completed ? (
                <Icon name="check" size={9} bold color="#fff" />
              ) : null}
            </span>
            <span className={`stage-ladder__label${reached ? ' is-on' : ''}`}>{label}</span>
          </div>
        )
      })}
    </div>
  )
}

import { useCallback, useEffect, useMemo, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { SwipeDeck } from './SwipeDeck'
import { HeartBurst } from '../../components/HeartBurst'
import { Icon } from '../../components/Icon'
import { characterApi } from '../../api/characterApi'
import { exploreApi } from '../../api/exploreApi'
import { openVideoCall } from '../../call/openVideoCall'
import type { ExploreCharacter } from '../../api/types'
import { displayTags, orderExplore } from '../../domain/exploreTags'
import { useAdultLock } from '../../hooks/useAdultLock'
import { remoteConfig } from '../../stores/remoteConfigStore'
import { useStageStore } from '../../stores/stageStore'
import { useLocale } from '../../i18n/LocaleProvider'
import { YOON_SEOA_PREVIEW_ID, YOON_SEOA_PREVIEW_PATH, yoonSeoaPreview } from './webPreviewCharacter'
import './ExplorePage.css'

const CARD_INDEX_KEY = 'explore.cardIndex'

/**
 * 탐색 탭. iOS `ExploreView` + `SwipeView` 대응.
 *
 * 카드 위치를 sessionStorage 에 둔다(iOS `@SceneStorage`). 프로필에 갔다 오면 이 화면이
 * 다시 만들어지는데, 0 으로 되돌리면 보던 인물이 사라지고 처음부터 다시 넘겨야 한다.
 */
export default function ExplorePage() {
  const navigate = useNavigate()
  const { locale, t } = useLocale()
  const applyStages = useStageStore((state) => state.apply)
  const stages = useStageStore((state) => state.stages)

  const [feed, setFeed] = useState<ExploreCharacter[]>([])
  const [index, setIndex] = useState(() => {
    const stored = window.sessionStorage.getItem(CARD_INDEX_KEY)
    const parsed = stored ? Number.parseInt(stored, 10) : 0
    return Number.isFinite(parsed) && parsed >= 0 ? parsed : 0
  })
  const [likedIds, setLikedIds] = useState<Set<string>>(new Set())
  const [burst, setBurst] = useState(0)
  const [loadState, setLoadState] = useState<'loading' | 'ready' | 'error'>('loading')

  useEffect(() => {
    window.sessionStorage.setItem(CARD_INDEX_KEY, String(index))
  }, [index])

  const loadFeed = useCallback(() => {
    const controller = new AbortController()
    setLoadState('loading')
    void exploreApi
      .fetch(20, null, controller.signal)
      .then((response) => {
        const characters = response.characters ?? []
        // 단계 캐시를 여기서도 채운다. 대화방 목록만 믿으면 채팅한 적 없는
        // 캐릭터는 여자친구여도 잠겨 보인다. 0 은 안 덮는다(stageStore 가 max 병합).
        const map: Record<string, number> = {}
        for (const character of characters) {
          if ((character.stage ?? 0) > 0) map[String(character.id)] = character.stage as number
        }
        applyStages(map)
        // 노출 순서는 원격 설정 `explore.preferred_order` — 받은 순간 한 번만 정렬해 넘기던 카드가 뒤섞이지 않게 한다.
        setFeed([yoonSeoaPreview, ...orderExplore(characters, remoteConfig.explorePreferredOrder())])
        setLoadState('ready')
      })
      .catch(() => {
        if (!controller.signal.aborted) setLoadState('error')
      })
    return () => controller.abort()
  }, [applyStages])

  useEffect(() => {
    const cancel = loadFeed()
    return cancel
  }, [loadFeed])

  const current = feed.length > 0 ? feed[((index % feed.length) + feed.length) % feed.length] : null
  const characterId = current ? String(current.id) : ''
  const isWebPreview = current?.id === YOON_SEOA_PREVIEW_ID
  const isGirlfriend = characterId ? stages[characterId] === 3 : false
  const isLiked = likedIds.has(characterId)

  const { isAdultLocked, requestAdultVerification } = useAdultLock()
  const currentLocked = isAdultLocked(current?.audience_rating)

  const tags = useMemo(() => (current ? displayTags(current) : []), [current])

  /** 낙관적으로 먼저 뒤집고 서버가 거절하면 되돌린다. */
  const toggleLike = useCallback(
    (wantsLike?: boolean) => {
      if (!current || current.id === YOON_SEOA_PREVIEW_ID) return
      const wasLiked = likedIds.has(characterId)
      const next = wantsLike ?? !wasLiked
      if (next === wasLiked) {
        // 이미 좋아요면 연출만 (iOS likeOnDoubleTap).
        setBurst((value) => value + 1)
        return
      }

      setLikedIds((prev) => {
        const copy = new Set(prev)
        if (next) copy.add(characterId)
        else copy.delete(characterId)
        return copy
      })
      if (next) setBurst((value) => value + 1)

      void characterApi.setFollowed(current.id, next).then((ok) => {
        if (ok) return
        setLikedIds((prev) => {
          const copy = new Set(prev)
          if (next) copy.delete(characterId)
          else copy.add(characterId)
          return copy
        })
      })
    },
    [current, characterId, likedIds],
  )

  /** 더블탭은 '좋아요 켜기'만 한다. 실수로 두 번 눌러 취소되면 억울하다. 잠긴 카드는 무시. */
  const onDoubleTap = useCallback(() => {
    if (!currentLocked && !isWebPreview) toggleLike(true)
  }, [currentLocked, isWebPreview, toggleLike])

  const navigateCard = useCallback(
    (step: -1 | 1) => {
      setIndex((value) => (feed.length > 0 ? (value + step + feed.length) % feed.length : 0))
    },
    [feed.length],
  )

  /**
   * 스와이프는 순서 넘김이다 — 왼쪽으로 밀면 다음, 오른쪽으로 밀면 이전. 예전에는 어느 쪽으로
   * 밀어도 다음 사람이 나와서 방금 지나친 사람에게 돌아갈 길이 없었다. 좌우 화살표·키보드와 같은 규칙.
   * 거절/보류 기록은 보내지 않는다 — 오른쪽이 "보류"가 아니라 "뒤로"가 됐으니 뜻이 맞지 않는다.
   */
  const onAdvance = useCallback(
    (direction: 'left' | 'right') => navigateCard(direction === 'left' ? 1 : -1),
    [navigateCard],
  )

  useEffect(() => {
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'ArrowLeft') navigateCard(-1)
      if (event.key === 'ArrowRight') navigateCard(1)
    }
    window.addEventListener('keydown', onKeyDown)
    return () => window.removeEventListener('keydown', onKeyDown)
  }, [navigateCard])

  /** 서버가 준비됐다고 한 캐릭터만 통화를 연다. 값이 없으면(구 응답) 열어 둔다. */
  const callEnabled = current?.call_enabled ?? true
  /** 여자친구면 그냥 거는 전화라 카메라, 아니면 마음을 얻으러 가는 길이라 하트다. */
  const callIcon = !callEnabled ? 'videocam_off' : isGirlfriend ? 'videocam' : 'favorite'

  // 이 판은 앞 카드의 것이다 — 덱 안에서 카드와 같이 옅어진다(iOS f540793 깜빡임 수정).
  const info = current && (
        <div className="explore__info">
          {/* 좋아요는 판 밖에 둔다. 통화·프로필과 나란히 앉으면 셋 다 같은
              무게로 보이는데, 이건 넘기면서 툭 누르는 것이지 고르는 게 아니다. */}
          {!isWebPreview && <div className="explore__like-row">
            <button
              type="button"
              className={`explore__like pressable${isLiked ? ' is-liked' : ''}`}
              aria-label={t(isLiked ? '관심 해제' : '관심 등록')}
              // 잠긴 캐릭터의 좋아요는 어차피 서버가 막는다 — 인증으로 안내한다.
              onClick={() => (currentLocked ? requestAdultVerification() : toggleLike())}
            >
              <Icon name="favorite" size={18} filled={isLiked} bold />
            </button>
          </div>}

          {isWebPreview && <span className="explore__preview-badge">웹에서 먼저 공개 · 이야기 미리보기</span>}

          {/* 관계는 이름보다 먼저 읽혀야 한다. */}
          {isGirlfriend && (
            <span className="explore__gf-badge">
              <Icon name="favorite" size={9} filled bold />
              {t('여자친구')}
            </span>
          )}

          <div className="explore__name-row">
            <h1 className="explore__name truncate">{current.name ?? ''}</h1>
            {current.age && <span className="explore__age">{locale === 'ko-KR' ? `${current.age}세` : locale === 'ja-JP' ? `${current.age}歳` : locale === 'hi-IN' ? `उम्र ${current.age} वर्ष` : `Age ${current.age}`}</span>}
            {current.age && current.job && <span className="explore__dot">·</span>}
            {current.job && <span className="explore__job">{current.job}</span>}
          </div>

          {tags.length > 0 && (
            <div className="explore__tags">
              {tags.map((tag) => (
                <span key={tag} className="explore__tag">
                  #{tag}
                </span>
              ))}
            </div>
          )}

          {/* 아직 여자친구가 아니면 이 통화는 그냥 통화가 아니라 미션이다 —
              이 화면에서 사람을 고르는 이유가 버튼에 적혀야 한다. */}
          {currentLocked ? (
            // 잠긴 카드의 통화·프로필은 서버가 어차피 막는다. 갈 수 있는 곳(성인인증) 하나만 남긴다.
            <div className="explore__row">
              <button type="button" className="explore__cta pressable" onClick={requestAdultVerification}>
                <Icon name="verified_user" size={13} filled bold />
                {t('성인인증 하고 보기')}
              </button>
            </div>
          ) : (
          <div className="explore__row">
            <button
              type="button"
              className="explore__cta pressable"
              disabled={!callEnabled}
              onClick={() => void openVideoCall(navigate, current.id)}
            >
              <Icon name={callIcon} size={13} filled bold />
              {isWebPreview ? '대화·통화 준비 중' : t(callEnabled ? (isGirlfriend ? '통화하기' : '여자친구 만들기') : '통화 준비 중')}
            </button>
            {/* 프로필은 통화로 가기 전에 들르는 곳이라 속을 비우고 테두리만 남긴다. */}
            <button
              type="button"
              className="explore__profile-btn pressable"
              onClick={() => navigate(isWebPreview ? YOON_SEOA_PREVIEW_PATH : `/characters/${current.id}`)}
            >
              {t('프로필')}
            </button>
          </div>
          )}
        </div>
  )

  return (
    <div className="explore">
      <button
        type="button"
        className="explore__web-character"
        onClick={() => navigate(YOON_SEOA_PREVIEW_PATH)}
      >
        <span>웹에서 먼저 만나는 새 캐릭터</span>
        <strong>카페 알바생 윤서아 →</strong>
      </button>
      <SwipeDeck
        feed={feed}
        index={index}
        onAdvance={onAdvance}
        onDoubleTap={onDoubleTap}
        overlay={info}
        isLocked={(character) => isAdultLocked(character.audience_rating)}
      />

      {!current && (
        <div className="explore__state" role={loadState === 'error' ? 'alert' : 'status'}>
          {loadState === 'loading' ? (
            <><div className="spinner" /><span>{t('캐릭터를 불러오는 중이에요')}</span></>
          ) : loadState === 'error' ? (
            <>
              <Icon name="error_outline" size={30} />
              <strong>{t('캐릭터를 불러오지 못했어요')}</strong>
              <button type="button" onClick={() => loadFeed()}>{t('다시 시도')}</button>
            </>
          ) : (
            <><Icon name="person_search" size={32} /><strong>{t('지금 만날 수 있는 캐릭터가 없어요')}</strong></>
          )}
        </div>
      )}

      {feed.length > 1 && (
        <nav className="explore__web-nav" aria-label={t('캐릭터 넘기기')}>
          <button type="button" aria-label={t('이전 캐릭터')} onClick={() => navigateCard(-1)}>
            <Icon name="chevron_left" size={30} bold />
          </button>
          <button type="button" aria-label={t('다음 캐릭터')} onClick={() => navigateCard(1)}>
            <Icon name="chevron_right" size={30} bold />
          </button>
        </nav>
      )}

      <HeartBurst trigger={burst} />
    </div>
  )
}

import { useCallback, useEffect, useMemo, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { SwipeDeck } from './SwipeDeck'
import { HeartBurst } from '../../components/HeartBurst'
import { Icon } from '../../components/Icon'
import { BackCircleButton } from '../../components/ScreenHeader'
import { characterApi } from '../../api/characterApi'
import { exploreApi } from '../../api/exploreApi'
import type { ExploreCharacter } from '../../api/types'
import { CHAT_LOCKED_TOAST, EXPLORE_PREFERRED_ORDER } from '../../config/constants'
import { displayTags, orderExplore } from '../../domain/exploreTags'
import { useStageStore } from '../../stores/stageStore'
import { showToast } from '../../stores/toastStore'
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

  useEffect(() => {
    window.sessionStorage.setItem(CARD_INDEX_KEY, String(index))
  }, [index])

  useEffect(() => {
    const controller = new AbortController()
    void exploreApi
      .fetch(20, null, controller.signal)
      .then((response) => {
        const characters = response.characters ?? []
        if (characters.length === 0) return
        // 단계 캐시를 여기서도 채운다. 대화방 목록만 믿으면 채팅한 적 없는
        // 캐릭터는 여자친구여도 잠겨 보인다. 0 은 안 덮는다(stageStore 가 max 병합).
        const map: Record<string, number> = {}
        for (const character of characters) {
          if ((character.stage ?? 0) > 0) map[String(character.id)] = character.stage as number
        }
        applyStages(map)
        setFeed(orderExplore(characters, EXPLORE_PREFERRED_ORDER))
      })
      .catch(() => {
        // 실패하면 화면이 비어 있다. 목업을 깔면 실제 인물로 바뀔 때 화면이 튄다.
      })
    return () => controller.abort()
  }, [applyStages])

  const current = feed.length > 0 ? feed[((index % feed.length) + feed.length) % feed.length] : null
  const characterId = current ? String(current.id) : ''
  const isGirlfriend = characterId ? stages[characterId] === 3 : false
  const isLiked = likedIds.has(characterId)

  const tags = useMemo(() => (current ? displayTags(current) : []), [current])

  /** 낙관적으로 먼저 뒤집고 서버가 거절하면 되돌린다. */
  const toggleLike = useCallback(
    (wantsLike?: boolean) => {
      if (!current) return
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

  /** 더블탭은 '좋아요 켜기'만 한다. 실수로 두 번 눌러 취소되면 억울하다. */
  const onDoubleTap = useCallback(() => toggleLike(true), [toggleLike])

  const onAdvance = useCallback(
    (direction: 'left' | 'right') => {
      if (current) void exploreApi.swipe(current.id, direction === 'left' ? 'reject' : 'defer')
      setIndex((value) => (feed.length > 0 ? (value + 1) % feed.length : 0))
    },
    [current, feed.length],
  )

  const openChat = useCallback(() => {
    if (!current) return
    if (isGirlfriend) navigate(`/chat/${current.id}`)
    else showToast(CHAT_LOCKED_TOAST, 'lock')
  }, [current, isGirlfriend, navigate])

  return (
    <div className="explore">
      <SwipeDeck feed={feed} index={index} onAdvance={onAdvance} onDoubleTap={onDoubleTap} />

      <div className="explore__back">
        <BackCircleButton />
      </div>

      {/*
        검색 진입점. iOS 에는 `.search` 로 가는 버튼이 어디에도 없어 사실상 닿을 수 없는
        화면이었다(SearchResultsView 의 뒤로가기로만 도달). 웹은 URL 라우트라 닿을 길이
        없으면 죽은 경로가 되므로 여기에 하나 둔다.
      */}
      <button
        type="button"
        className="explore__search icon-btn"
        aria-label="검색"
        onClick={() => navigate('/search')}
      >
        <Icon name="search" size={18} bold />
      </button>

      {current && (
        <div className="explore__info">
          <div className="explore__name-row">
            <h1 className="explore__name truncate">{current.name ?? ''}</h1>
            {isGirlfriend && (
              <span className="explore__gf-badge">
                <Icon name="favorite" size={9} filled bold />
                여자친구
              </span>
            )}
            <div className="spacer" />
            <button
              type="button"
              className={`explore__like${isLiked ? ' is-liked' : ''}`}
              aria-label={isLiked ? '좋아요 취소' : '좋아요'}
              onClick={() => toggleLike()}
            >
              <Icon name="favorite" size={18} filled={isLiked} bold />
            </button>
          </div>

          <div className="explore__meta">
            {current.age && <span className="explore__age">{current.age}세</span>}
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

          <button
            type="button"
            className="explore__cta"
            onClick={() => navigate(`/call/${current.id}/stage`)}
          >
            <Icon name="videocam" size={13} filled />
            {isGirlfriend ? '영상통화하기' : '통화 도전하기'}
          </button>

          <div className="explore__row">
            <button
              type="button"
              className={`explore__secondary${isGirlfriend ? '' : ' is-locked'}`}
              onClick={openChat}
            >
              <Icon name={isGirlfriend ? 'chat_bubble' : 'lock'} size={11} filled />
              채팅하기
            </button>
            <button
              type="button"
              className="explore__secondary"
              onClick={() => navigate(`/characters/${current.id}`)}
            >
              <Icon name="person" size={11} filled />
              프로필 보기
            </button>
          </div>
        </div>
      )}

      <HeartBurst trigger={burst} />
    </div>
  )
}

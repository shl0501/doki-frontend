import { useCallback, useEffect, useRef, useState } from 'react'
import { SwipeCard } from './SwipeCard'
import { SWIPE_FLYOUT_FALLBACK_MS } from '../../config/constants'
import { usePointerSwipe } from '../../hooks/usePointerSwipe'
import { useDoubleTap } from '../../hooks/useDoubleTap'
import type { ExploreCharacter } from '../../api/types'

/**
 * 카드 덱. iOS `SwipeView.swipeCard` 의 애니메이션 수식을 그대로 옮겼다.
 *
 * **두 장만 마운트한다.** 전면 + 후면. 셋 이상 두면 프로필 영상(7~31MB)이 동시에
 * 여러 개 열려 정작 보고 있는 카드가 밀린다.
 *
 * 드래그 → 시각 변수 매핑(iOS 와 동일):
 *   ratio        = min(|dx| / width, 1)
 *   frontScale   = 1 - 0.95 * ratio²      (지수적 축소 — 밀어낼수록 빨려 들어간다)
 *   frontOpacity = 1 - ratio³             (초반엔 거의 선명하게)
 *   backScale    = 0.9 + 0.1 * ratio      (뒤 카드가 앞으로 올라오며 커짐)
 *   backOpacity  = 0.55 + 0.45 * ratio
 *
 * `overlay`(이름·태그·CTA 판)는 **앞 카드의 것이다.** 그러니 앞 카드와 같이 사라져야 한다 —
 * 고정해 두면 넘기는 0.4초 동안 뒷사람 영상 위에 앞사람 이름이 그대로 남는다(iOS f540793).
 * 덱 안에서 `frontOpacity` 로 같이 옅어진다. 판 위의 포인터는 덱의 드래그로 새지 않게 막는다.
 *
 * 교체 시점은 **앞 카드의 `transitionend`** 가 알려 준다(iOS completionCriteria). 타이머는 그 둘이
 * 정확히 같은 순간에 끝나지 않아 한 프레임 동안 방금 밀어낸 인물이 화면을 채웠다. 다만 백그라운드
 * 탭·reduced-motion 처럼 transition 이 안 뜨는 경우를 위해 안전 타이머는 남긴다 — 먼저 온 쪽이 커밋한다.
 */
interface SwipeDeckProps {
  feed: ExploreCharacter[]
  index: number
  onAdvance: (direction: 'left' | 'right') => void
  onDoubleTap: () => void
  overlay?: React.ReactNode
  /** 성인인증 전의 ADULT 카드 판정 — 카드가 흐림 막을 얹는다. */
  isLocked?: (character: ExploreCharacter) => boolean
}

export function SwipeDeck({ feed, index, onAdvance, onDoubleTap, overlay, isLocked }: SwipeDeckProps) {
  const container = useRef<HTMLDivElement | null>(null)
  const [width, setWidth] = useState(390)
  /** 커밋 후 날아가는 중. 이 동안에는 제스처를 받지 않는다. */
  const [flyout, setFlyout] = useState<'left' | 'right' | null>(null)
  const flyoutTimer = useRef<number | null>(null)
  const settle = useRef<(() => void) | null>(null)

  useEffect(() => {
    const node = container.current
    if (!node) return
    const observer = new ResizeObserver(([entry]) => {
      setWidth(entry.contentRect.width)
    })
    observer.observe(node)
    setWidth(node.getBoundingClientRect().width)
    return () => observer.disconnect()
  }, [])

  useEffect(
    () => () => {
      if (flyoutTimer.current !== null) window.clearTimeout(flyoutTimer.current)
    },
    [],
  )

  const commitRef = useRef<(direction: 'left' | 'right') => void>(() => {})

  const { state, handlers, reset } = usePointerSwipe({
    width,
    onCommit: (direction) => commitRef.current(direction),
    enabled: flyout === null && feed.length > 0,
  })

  const commit = useCallback(
    (direction: 'left' | 'right') => {
      if (flyout) return
      setFlyout(direction)
      // 날아가는 시간: 이동 거리 / 최대 속도(800pt/s), 최소 0.35s — iOS 와 같은 규칙.
      const distance = Math.hypot(width * 1.2, width * 0.35)
      const duration = Math.max(0.35, distance / 800)
      // 카드 교체 + 리셋은 한 번에 — transitionend 든 안전 타이머든 먼저 온 쪽이 부르고 나머지는 해제.
      settle.current = () => {
        settle.current = null
        if (flyoutTimer.current !== null) window.clearTimeout(flyoutTimer.current)
        flyoutTimer.current = null
        setFlyout(null)
        reset()
        onAdvance(direction)
      }
      flyoutTimer.current = window.setTimeout(() => settle.current?.(), duration * 1000 + SWIPE_FLYOUT_FALLBACK_MS)
    },
    [flyout, onAdvance, reset, width],
  )

  useEffect(() => {
    commitRef.current = commit
  }, [commit])

  const onFrontTransitionEnd = useCallback(
    (event: React.TransitionEvent<HTMLDivElement>) => {
      if (!flyout || event.target !== event.currentTarget || event.propertyName !== 'transform') return
      settle.current?.()
    },
    [flyout],
  )

  const rawDoubleTap = useDoubleTap(onDoubleTap)

  /**
   * 드래그로 끝난 pointerup 은 탭이 아니다. 30px 은 useDoubleTap 의 slop 과 같은 값이다.
   */
  const handlePointerUp = useCallback(
    (event: React.PointerEvent) => {
      if (Math.hypot(state.dx, state.dy) < 30) rawDoubleTap(event)
    },
    [rawDoubleTap, state.dx, state.dy],
  )

  if (feed.length === 0) return <div className="swipe-deck" ref={container} />

  const count = feed.length
  const frontIndex = ((index % count) + count) % count

  // 날아가는 중에는 목표 지점으로 밀어 두고 transition 이 마무리한다.
  const dx = flyout ? (flyout === 'left' ? -width * 1.2 : width * 1.2) : state.dx
  // 뒤 카드는 손이 가는 방향의 이웃이다 — 오른쪽으로 밀면 이전 사람, 아니면 다음 사람.
  // 손을 대기 전에는 다음 사람을 깔아 둔다(앞으로 넘기는 쪽이 훨씬 잦다).
  const towardPrevious = flyout ? flyout === 'right' : state.dx > 0
  const backIndex = count > 1 ? (towardPrevious ? (frontIndex - 1 + count) % count : (frontIndex + 1) % count) : null
  const dy = flyout ? -width * 0.35 : state.dy

  const ratio = Math.min(Math.abs(dx) / Math.max(width, 1), 1)
  const frontScale = 1 - 0.95 * ratio * ratio
  const frontOpacity = 1 - ratio * ratio * ratio
  const backScale = 0.9 + 0.1 * ratio
  const backOpacity = 0.55 + 0.45 * ratio

  // 손을 뗀 뒤(플라이아웃·복귀)에만 transition 을 건다. 드래그 중엔 손을 그대로 따라야 한다.
  const settling = !state.isDragging
  const distance = Math.hypot(width * 1.2, width * 0.35)
  const flyDuration = Math.max(0.35, distance / 800)

  return (
    <div
      className="swipe-deck"
      ref={container}
      onPointerDown={handlers.onPointerDown}
      onPointerMove={handlers.onPointerMove}
      onPointerCancel={handlers.onPointerCancel}
      onPointerUp={(event) => {
        handlePointerUp(event)
        handlers.onPointerUp(event)
      }}
    >
      {backIndex !== null && (
        <SwipeCard
          // 뒤 카드가 다음 렌더에서 앞 카드가 되어도 같은 video DOM을 유지한다.
          // 역할(front/back)을 key에 넣으면 승격 순간 video가 다시 만들어져
          // 포스터나 그 다음 카드가 한 프레임 비칠 수 있다.
          key={`character-${feed[backIndex].id}`}
          character={feed[backIndex]}
          isFront={false}
          locked={isLocked?.(feed[backIndex]) ?? false}
          style={{
            zIndex: 0,
            transform: `scale(${backScale})`,
            opacity: backOpacity,
            transition: settling ? 'transform 0.35s ease-out, opacity 0.35s ease-out' : 'none',
          }}
        />
      )}
      <SwipeCard
        key={`character-${feed[frontIndex].id}`}
        character={feed[frontIndex]}
        isFront
        locked={isLocked?.(feed[frontIndex]) ?? false}
        onTransitionEnd={onFrontTransitionEnd}
        style={{
          zIndex: 1,
          transform: `translate(${dx}px, ${dy * 0.15}px) scale(${frontScale})`,
          opacity: frontOpacity,
          transition: settling
            ? flyout
              ? `transform ${flyDuration}s ease-out, opacity ${flyDuration}s ease-out`
              : 'transform 0.35s cubic-bezier(0.2,0.9,0.3,1), opacity 0.35s ease-out'
            : 'none',
        }}
      />
      {overlay !== undefined && (
        // 이 판은 앞 카드의 것이다 — 카드가 밀려나는 만큼 같이 옅어진다.
        // stopPropagation 이 없으면 하트·CTA 를 누를 때 덱의 드래그가 시작된다.
        <div
          className="swipe-deck__overlay"
          style={{ opacity: frontOpacity, transition: settling && !flyout ? 'opacity 0.35s ease-out' : 'none' }}
          onPointerDown={(event) => event.stopPropagation()}
          onPointerUp={(event) => event.stopPropagation()}
        >
          {overlay}
        </div>
      )}
    </div>
  )
}

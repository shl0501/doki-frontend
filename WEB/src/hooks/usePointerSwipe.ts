import { useCallback, useRef, useState } from 'react'
import { SWIPE_COMMIT_RATIO, SWIPE_FLICK_MULTIPLIER } from '../config/constants'

/**
 * 카드 스와이프 제스처. iOS `SwipeView.dragGesture` 대응.
 *
 * Pointer Events 를 쓰는 이유는 마우스·터치·펜을 한 코드로 받기 위해서다.
 * `setPointerCapture` 로 포인터를 카드에 묶어 두면, 손가락이 카드 밖으로 나가도
 * 이벤트가 계속 온다 — 안 묶으면 빠르게 밀 때 카드가 중간에 멈춘다.
 *
 * 커밋 판정은 두 갈래다(iOS 와 동일):
 *   ① 실제 이동이 width * 0.22 를 넘었거나
 *   ② 속도로 예측한 이동이 그 1.8배를 넘었을 때(플릭)
 */
export interface SwipeState {
  dx: number
  dy: number
  isDragging: boolean
}

interface Options {
  /** 커밋 기준을 만드는 폭. 보통 카드 너비다. */
  width: number
  onCommit: (direction: 'left' | 'right') => void
  enabled?: boolean
}

export interface PointerSwipeHandlers {
  onPointerDown: (event: React.PointerEvent) => void
  onPointerMove: (event: React.PointerEvent) => void
  onPointerUp: (event: React.PointerEvent) => void
  onPointerCancel: (event: React.PointerEvent) => void
}

export function usePointerSwipe(options: Options): {
  state: SwipeState
  handlers: PointerSwipeHandlers
  reset: () => void
} {
  const { width, onCommit, enabled = true } = options
  const [state, setState] = useState<SwipeState>({ dx: 0, dy: 0, isDragging: false })

  const start = useRef<{ x: number; y: number; t: number } | null>(null)
  const last = useRef<{ x: number; y: number; t: number } | null>(null)
  const activePointer = useRef<number | null>(null)

  const reset = useCallback(() => {
    setState({ dx: 0, dy: 0, isDragging: false })
  }, [])

  const onPointerDown = useCallback(
    (event: React.PointerEvent) => {
      if (!enabled || activePointer.current !== null) return
      activePointer.current = event.pointerId
      const now = performance.now()
      start.current = { x: event.clientX, y: event.clientY, t: now }
      last.current = { x: event.clientX, y: event.clientY, t: now }
      event.currentTarget.setPointerCapture(event.pointerId)
      setState({ dx: 0, dy: 0, isDragging: true })
    },
    [enabled],
  )

  const onPointerMove = useCallback((event: React.PointerEvent) => {
    if (activePointer.current !== event.pointerId || !start.current) return
    last.current = { x: event.clientX, y: event.clientY, t: performance.now() }
    setState({
      dx: event.clientX - start.current.x,
      dy: event.clientY - start.current.y,
      isDragging: true,
    })
  }, [])

  const finish = useCallback(
    (event: React.PointerEvent, cancelled: boolean) => {
      if (activePointer.current !== event.pointerId) return
      activePointer.current = null
      if (event.currentTarget.hasPointerCapture(event.pointerId)) {
        event.currentTarget.releasePointerCapture(event.pointerId)
      }

      const origin = start.current
      const tail = last.current
      start.current = null
      last.current = null

      if (cancelled || !origin || !tail) {
        reset()
        return
      }

      const actual = tail.x - origin.x
      // SwiftUI 의 predictedEndTranslation 근사: 마지막 구간 속도로 관성 거리를 추정한다.
      const elapsed = Math.max(tail.t - origin.t, 1)
      const velocity = actual / elapsed // px/ms
      const predicted = actual + velocity * 120

      const commitThreshold = width * SWIPE_COMMIT_RATIO
      if (
        Math.abs(actual) > commitThreshold ||
        Math.abs(predicted) > commitThreshold * SWIPE_FLICK_MULTIPLIER
      ) {
        onCommit(actual < 0 ? 'left' : 'right')
        return
      }
      reset()
    },
    [onCommit, reset, width],
  )

  const onPointerUp = useCallback(
    (event: React.PointerEvent) => finish(event, false),
    [finish],
  )
  const onPointerCancel = useCallback(
    (event: React.PointerEvent) => finish(event, true),
    [finish],
  )

  return {
    state,
    handlers: { onPointerDown, onPointerMove, onPointerUp, onPointerCancel },
    reset,
  }
}

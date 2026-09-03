import { useCallback, useRef } from 'react'
import { LONG_PRESS_MS, LONG_PRESS_SLOP_PX } from '../config/constants'

/**
 * 길게 누름 — iOS `.contextMenu`(채팅 버블 신고) 대응.
 *
 * pointerdown 에서 타이머를 걸고, 손가락이 slop 을 넘게 움직이거나 떼면 취소한다.
 * `onContextMenu` 는 preventDefault 로 브라우저 메뉴를 막는다(모바일 롱프레스가 그걸 띄운다).
 * 스크롤을 막지 않는다 — `touch-action` 은 그대로 둔다.
 */
export function useLongPress(onLongPress: () => void, options: { ms?: number; slopPx?: number } = {}) {
  const { ms = LONG_PRESS_MS, slopPx = LONG_PRESS_SLOP_PX } = options
  const timer = useRef<number | null>(null)
  const start = useRef<{ x: number; y: number } | null>(null)
  const fired = useRef(false)

  const cancel = useCallback(() => {
    if (timer.current !== null) window.clearTimeout(timer.current)
    timer.current = null
    start.current = null
  }, [])

  const onPointerDown = useCallback(
    (event: React.PointerEvent) => {
      if (event.button !== 0 && event.pointerType === 'mouse') return
      cancel()
      fired.current = false
      start.current = { x: event.clientX, y: event.clientY }
      timer.current = window.setTimeout(() => {
        timer.current = null
        fired.current = true
        onLongPress()
      }, ms)
    },
    [cancel, ms, onLongPress],
  )

  const onPointerMove = useCallback(
    (event: React.PointerEvent) => {
      if (!start.current) return
      if (Math.hypot(event.clientX - start.current.x, event.clientY - start.current.y) > slopPx) cancel()
    },
    [cancel, slopPx],
  )

  const onContextMenu = useCallback((event: React.MouseEvent) => {
    event.preventDefault()
  }, [])

  /** 롱프레스가 발동한 뒤의 click 은 삼킨다 — 안 그러면 메뉴가 뜬 직후 탭이 또 먹는다. */
  const onClickCapture = useCallback((event: React.MouseEvent) => {
    if (fired.current) {
      event.preventDefault()
      event.stopPropagation()
      fired.current = false
    }
  }, [])

  return {
    onPointerDown,
    onPointerMove,
    onPointerUp: cancel,
    onPointerCancel: cancel,
    onPointerLeave: cancel,
    onContextMenu,
    onClickCapture,
  }
}

import { useCallback, useRef, useState } from 'react'
import type { MouseEvent as ReactMouseEvent, PointerEvent as ReactPointerEvent } from 'react'

export type DragScrollAxis = 'x' | 'y' | 'both'

interface DragOrigin {
  pointerId: number
  x: number
  y: number
  scrollLeft: number
  scrollTop: number
  moved: boolean
  captured: boolean
}

/**
 * 데스크톱에서도 손가락처럼 눌러 끌어 스크롤한다.
 *
 * 6px 전에는 평범한 클릭으로 두고, 그 이상 움직였을 때만 포인터를 잡는다. 그래서 카드와
 * 버튼은 클릭도 되고 드래그 시작점도 된다. 실제 드래그 뒤 발생하는 click은 한 번 막아
 * 옆으로 넘긴 카드가 뜻하지 않게 열리지 않게 한다. 터치·펜은 브라우저의 네이티브 스크롤을 쓴다.
 */
export function useDragScroll<T extends HTMLElement>(axis: DragScrollAxis = 'both', enabled = true) {
  const origin = useRef<DragOrigin | null>(null)
  const suppressClick = useRef(false)
  const [dragging, setDragging] = useState(false)

  const onPointerDown = useCallback(
    (event: ReactPointerEvent<T>) => {
      if (!enabled || event.pointerType !== 'mouse' || event.button !== 0) return
      const target = event.target instanceof Element ? event.target : null
      const nestedRoot = target?.closest('[data-drag-scroll-root]')
      if (nestedRoot && nestedRoot !== event.currentTarget) return
      if (target?.closest('input, textarea, select, [data-drag-scroll-ignore]')) return

      origin.current = {
        pointerId: event.pointerId,
        x: event.clientX,
        y: event.clientY,
        scrollLeft: event.currentTarget.scrollLeft,
        scrollTop: event.currentTarget.scrollTop,
        moved: false,
        captured: false,
      }
    },
    [enabled],
  )

  const onPointerMove = useCallback(
    (event: ReactPointerEvent<T>) => {
      const start = origin.current
      if (!start || start.pointerId !== event.pointerId) return
      const dx = event.clientX - start.x
      const dy = event.clientY - start.y
      const primary = axis === 'x' ? Math.abs(dx) : axis === 'y' ? Math.abs(dy) : Math.hypot(dx, dy)
      if (!start.moved && primary < 6) return
      // 가로 캐러셀 안에서 세로로 끄는 동작(또는 그 반대)을 가로채지 않는다.
      if (!start.moved && axis === 'x' && Math.abs(dx) <= Math.abs(dy)) return
      if (!start.moved && axis === 'y' && Math.abs(dy) <= Math.abs(dx)) return

      if (!start.captured) {
        start.captured = true
        start.moved = true
        event.currentTarget.setPointerCapture(event.pointerId)
        setDragging(true)
      }
      event.preventDefault()
      if (axis !== 'y') event.currentTarget.scrollLeft = start.scrollLeft - dx
      if (axis !== 'x') event.currentTarget.scrollTop = start.scrollTop - dy
    },
    [axis],
  )

  const finish = useCallback((event: ReactPointerEvent<T>) => {
    const start = origin.current
    if (!start || start.pointerId !== event.pointerId) return
    origin.current = null
    if (start.captured && event.currentTarget.hasPointerCapture(event.pointerId)) {
      event.currentTarget.releasePointerCapture(event.pointerId)
    }
    if (start.moved) {
      suppressClick.current = true
      window.setTimeout(() => {
        suppressClick.current = false
      }, 0)
    }
    setDragging(false)
  }, [])

  const onClickCapture = useCallback((event: ReactMouseEvent<T>) => {
    if (!suppressClick.current) return
    suppressClick.current = false
    event.preventDefault()
    event.stopPropagation()
  }, [])

  return {
    onPointerDown,
    onPointerMove,
    onPointerUp: finish,
    onPointerCancel: finish,
    onClickCapture,
    'data-drag-scroll-root': 'true',
    'data-dragging': dragging ? 'true' : 'false',
    'data-drag-scroll-axis': axis,
  } as const
}

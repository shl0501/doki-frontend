import { useCallback, useRef } from 'react'
import { DOUBLE_TAP_MS, DOUBLE_TAP_SLOP_PX } from '../config/constants'

/**
 * 한 번 탭 / 두 번 탭을 가른다. iOS `.onTapGesture(count: 2)` + `count: 1` 조합 대응.
 *
 * SwiftUI 는 두 제스처를 선언 순서로 조정해 주지만 DOM 에는 그런 게 없다. 그래서
 * 첫 탭을 300ms 붙잡아 두고, 그 안에 두 번째 탭이 30px 안에서 오면 더블탭으로 본다.
 *
 * `onSingleTap` 을 안 넘기면 붙잡을 이유가 없으므로 첫 탭을 지연시키지 않는다 —
 * 더블탭만 듣는 화면(스와이프 카드)에서 반응이 늦어지지 않게 하는 장치다.
 */
export function useDoubleTap(
  onDoubleTap: () => void,
  onSingleTap?: () => void,
): (event: React.PointerEvent | React.MouseEvent) => void {
  const lastTap = useRef<{ x: number; y: number; t: number } | null>(null)
  const pendingSingle = useRef<number | null>(null)

  return useCallback(
    (event) => {
      const now = performance.now()
      const x = event.clientX
      const y = event.clientY
      const previous = lastTap.current

      const isDouble =
        previous !== null &&
        now - previous.t < DOUBLE_TAP_MS &&
        Math.abs(x - previous.x) < DOUBLE_TAP_SLOP_PX &&
        Math.abs(y - previous.y) < DOUBLE_TAP_SLOP_PX

      if (isDouble) {
        lastTap.current = null
        if (pendingSingle.current !== null) {
          window.clearTimeout(pendingSingle.current)
          pendingSingle.current = null
        }
        onDoubleTap()
        return
      }

      lastTap.current = { x, y, t: now }
      if (!onSingleTap) return

      if (pendingSingle.current !== null) window.clearTimeout(pendingSingle.current)
      pendingSingle.current = window.setTimeout(() => {
        pendingSingle.current = null
        onSingleTap()
      }, DOUBLE_TAP_MS)
    },
    [onDoubleTap, onSingleTap],
  )
}

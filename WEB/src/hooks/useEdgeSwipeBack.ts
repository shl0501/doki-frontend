import { useEffect, type RefObject } from 'react'
import { useLocation } from 'react-router-dom'
import {
  EDGE_BACK_ANIM_MS,
  EDGE_BACK_MAX_DY,
  EDGE_BACK_MIN_DISTANCE,
  EDGE_BACK_MIN_DX,
  EDGE_BACK_START_X,
} from '../config/constants'
import { edgeBackTarget } from '../domain/edgeBack'
import { useSafeBack } from './useSafeBack'

/**
 * 왼쪽 가장자리 스와이프 → 뒤로 — iOS `ContentView` 의 `simultaneousGesture(DragGesture)` 대응.
 *
 * NavigationStack 이 아니라서 iOS 의 몸에 밴 제스처가 없었다(HIG). 버블 단계 passive 리스너라
 * 스크롤·스와이프덱을 막지 않고, 가장자리에서 시작해 오른쪽으로 충분히 끌었을 때만 잡는다.
 * 브라우저 자체의 히스토리 스와이프는 그대로 둔다(막지 않는다 — README "웹이라서 다른 것").
 *
 * 발동 시 셸에 `is-edge-back` 을 잠깐 붙여 들어오는 화면이 왼쪽에서 밀려 들어오게 한다.
 */
export function useEdgeSwipeBack(canvasRef: RefObject<HTMLElement | null>) {
  const { pathname } = useLocation()
  const target = edgeBackTarget(pathname)
  const safeBack = useSafeBack(target !== null && target !== 'back' ? target : undefined)

  useEffect(() => {
    const canvas = canvasRef.current
    if (!canvas) return

    let start: { x: number; y: number; id: number } | null = null

    const onDown = (event: PointerEvent) => {
      const rect = canvas.getBoundingClientRect()
      if (event.clientX - rect.left >= EDGE_BACK_START_X) {
        start = null
        return
      }
      start = { x: event.clientX, y: event.clientY, id: event.pointerId }
    }

    const onUp = (event: PointerEvent) => {
      if (!start || start.id !== event.pointerId) return
      const dx = event.clientX - start.x
      const dy = event.clientY - start.y
      start = null
      if (Math.hypot(dx, dy) < EDGE_BACK_MIN_DISTANCE) return
      if (dx <= EDGE_BACK_MIN_DX || Math.abs(dy) >= EDGE_BACK_MAX_DY) return
      if (target === null) return

      canvas.classList.add('is-edge-back')
      window.setTimeout(() => canvas.classList.remove('is-edge-back'), EDGE_BACK_ANIM_MS)
      safeBack()
    }

    const onCancel = () => {
      start = null
    }

    canvas.addEventListener('pointerdown', onDown, { passive: true })
    canvas.addEventListener('pointerup', onUp, { passive: true })
    canvas.addEventListener('pointercancel', onCancel, { passive: true })
    return () => {
      canvas.removeEventListener('pointerdown', onDown)
      canvas.removeEventListener('pointerup', onUp)
      canvas.removeEventListener('pointercancel', onCancel)
    }
  }, [canvasRef, safeBack, target])
}

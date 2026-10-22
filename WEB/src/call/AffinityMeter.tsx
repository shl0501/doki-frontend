import { useCallback, useEffect, useLayoutEffect, useRef, useState, type CSSProperties, type PointerEvent } from 'react'
import { isAffinityHidden, visibleAffinity } from './affinityVisibility'
import { Icon } from '../components/Icon'
import { useLocale } from '../i18n/LocaleProvider'
import type { StreamAffinity } from '../domain/conversationTurnState'

const AFFINITY_CATEGORY_LABEL: Record<string, string> = {
  INTEREST: 'affinity.category.interest',
  CARE: 'affinity.category.care',
  CHARM: 'affinity.category.charm',
  SINCERITY: 'affinity.category.sincerity',
  CERTAINTY: 'affinity.category.certainty',
}

/** 기기에 남기는 게이지 자리. 빈 칸 안의 비율(0…1)이라 화면 크기가 달라도 같은 곳에 선다. */
const POSITION_KEY = 'dokilabs.callAffinityMeter.position'
/** 이만큼은 끌어야 움직인다 — 살짝 닿은 것은 끌기가 아니다. */
const DRAG_THRESHOLD = 6
const EDGE = 8

interface Fraction { x: number; y: number }
interface Bounds { minX: number; maxX: number; minY: number; maxY: number }

const clamp01 = (value: number) => Math.max(0, Math.min(1, value))

function readSavedPosition(): Fraction | null {
  try {
    const raw = window.localStorage.getItem(POSITION_KEY)
    if (!raw) return null
    const value = JSON.parse(raw) as Partial<Fraction>
    if (typeof value.x !== 'number' || typeof value.y !== 'number') return null
    return { x: clamp01(value.x), y: clamp01(value.y) }
  } catch {
    return null
  }
}

function savePosition(position: Fraction) {
  try { window.localStorage.setItem(POSITION_KEY, JSON.stringify(position)) } catch { /* 저장 못 해도 이번 통화에서는 그 자리에 둔다 */ }
}

/**
 * 게이지가 설 수 있는 영역(영상 영역 기준 px). 영상 위에 겹친 헤더 아래·하단 조작부 위·좌우 안쪽.
 * 데스크톱처럼 헤더·조작부가 영상 밖에 있으면 영상 영역 전체다.
 */
function measureBounds(element: HTMLElement): Bounds | null {
  const stage = element.offsetParent as HTMLElement | null
  if (!stage) return null
  const area = stage.getBoundingClientRect()
  const width = element.offsetWidth
  const height = element.offsetHeight
  const root = element.closest('.videocall')
  const header = root?.querySelector('.videocall__header')?.getBoundingClientRect()
  const dock = root?.querySelector('.videocall__dock')?.getBoundingClientRect()
  let minY = EDGE
  if (header && header.bottom > area.top && header.bottom < area.bottom) minY = Math.max(minY, header.bottom - area.top + EDGE)
  let maxY = area.height - height - EDGE
  if (dock && dock.top > area.top && dock.top < area.bottom) maxY = Math.min(maxY, dock.top - area.top - height - EDGE)
  const minX = EDGE
  return { minX, maxX: Math.max(minX, area.width - width - EDGE), minY, maxY: Math.max(minY, maxY) }
}

/**
 * 끌어 옮기는 게이지. 2026-10-21 — 영상 위 가운데 붙어 있던 게이지가 캐릭터 얼굴을 가릴 때가 있었다.
 * 마우스·터치 모두 포인터 이벤트로 받고, 놓으면 자리를 기기에 남긴다. 옮긴 적이 없으면 CSS 기본 자리 그대로다.
 */
function useDraggableMeter(enabled: boolean) {
  const ref = useRef<HTMLDivElement>(null)
  const [position, setPosition] = useState<Fraction | null>(() => (enabled ? readSavedPosition() : null))
  const [bounds, setBounds] = useState<Bounds | null>(null)
  const drag = useRef<{ pointerId: number; startX: number; startY: number; left: number; top: number; moved: boolean; bounds: Bounds } | null>(null)
  const [dragging, setDragging] = useState(false)

  const remeasure = useCallback(() => {
    if (ref.current) setBounds(measureBounds(ref.current))
  }, [])
  // 남겨 둔 자리가 있으면 처음 그릴 때 한 번 잰다. 끄는 동안의 자리 변화마다 다시 재지는 않는다.
  const hasPosition = position !== null
  useLayoutEffect(() => { if (enabled && hasPosition) remeasure() }, [enabled, hasPosition, remeasure])
  useEffect(() => {
    if (!enabled) return
    window.addEventListener('resize', remeasure)
    return () => window.removeEventListener('resize', remeasure)
  }, [enabled, remeasure])

  const onPointerDown = (event: PointerEvent<HTMLDivElement>) => {
    const element = ref.current
    if (!enabled || !element || event.button !== 0) return
    const measured = measureBounds(element)
    const stage = element.offsetParent as HTMLElement | null
    if (!measured || !stage) return
    const rect = element.getBoundingClientRect()
    const area = stage.getBoundingClientRect()
    drag.current = { pointerId: event.pointerId, startX: event.clientX, startY: event.clientY, left: rect.left - area.left, top: rect.top - area.top, moved: false, bounds: measured }
    element.setPointerCapture?.(event.pointerId)
  }
  const onPointerMove = (event: PointerEvent<HTMLDivElement>) => {
    const current = drag.current
    if (!current || current.pointerId !== event.pointerId) return
    const dx = event.clientX - current.startX
    const dy = event.clientY - current.startY
    if (!current.moved && Math.hypot(dx, dy) < DRAG_THRESHOLD) return
    if (!current.moved) { current.moved = true; setDragging(true) }
    const b = current.bounds
    const left = Math.max(b.minX, Math.min(b.maxX, current.left + dx))
    const top = Math.max(b.minY, Math.min(b.maxY, current.top + dy))
    setBounds(b)
    setPosition({
      x: b.maxX > b.minX ? (left - b.minX) / (b.maxX - b.minX) : 0.5,
      y: b.maxY > b.minY ? (top - b.minY) / (b.maxY - b.minY) : 0,
    })
  }
  const onPointerEnd = (event: PointerEvent<HTMLDivElement>) => {
    const current = drag.current
    if (!current || current.pointerId !== event.pointerId) return
    drag.current = null
    if (current.moved) {
      setDragging(false)
      setPosition((value) => { if (value) savePosition(value); return value })
    }
  }

  const style: CSSProperties | undefined = enabled && position && bounds
    ? {
        left: bounds.minX + (bounds.maxX - bounds.minX) * position.x,
        top: bounds.minY + (bounds.maxY - bounds.minY) * position.y,
        transform: 'none',
      }
    : undefined
  const handlers = enabled
    ? { onPointerDown, onPointerMove, onPointerUp: onPointerEnd, onPointerCancel: onPointerEnd }
    : {}
  return { ref, style, handlers, dragging }
}

export function AffinityMeter({ affinity: assessment, usedTurns, draggable = false }: {
  affinity: StreamAffinity | null
  usedTurns: number
  /** 영상 위에 뜬 게이지만 끌어 옮긴다. */
  draggable?: boolean
}) {
  const { t } = useLocale()
  const { ref: meterRef, style: meterStyle, handlers: meterHandlers, dragging } = useDraggableMeter(draggable)
  const hidden = isAffinityHidden(usedTurns, assessment?.lastTurn?.turnNo)
  const affinity = visibleAffinity(assessment, usedTurns)
  const progress = affinity ? Math.max(0, Math.min(100, (affinity.score / affinity.target) * 100)) : 0
  const delta = affinity?.lastTurn?.turnTotal ?? 0
  const category = affinity?.lastTurn?.topCategory
  // 아는 범주만 번역하고, 표에 없는 서버 범주는 그대로 보인다.
  const categoryLabel = category ? (Object.hasOwn(AFFINITY_CATEGORY_LABEL, category) ? t(AFFINITY_CATEGORY_LABEL[category]) : category) : null
  const deltaLabel = delta === 0
    ? t('affinity.noChange')
    : `${categoryLabel ? `${categoryLabel} ` : ''}${delta > 0 ? '+' : ''}${delta}`
  return (
    <div
      ref={meterRef}
      className={`videocall__affinity${draggable ? ' is-draggable' : ''}${dragging ? ' is-dragging' : ''}`}
      style={meterStyle}
      {...meterHandlers}
      role={hidden ? "status" : "meter"}
      aria-label={hidden ? t('affinity.hiddenAria') : affinity ? t('affinity.valueAria', { score: affinity.score, target: affinity.target }) : t('affinity.pendingAria')}
      aria-valuemin={hidden ? undefined : 0}
      aria-valuemax={hidden ? undefined : affinity?.target ?? 100}
      aria-valuenow={affinity?.score}
    >
      <div className="videocall__affinity-value">
        <Icon name="favorite" size={13} filled />
        <span>{t('affinity.label')}</span>
        {hidden ? <small>{t('affinity.hidden')}</small> : affinity ? <><strong>{affinity.score}</strong><small>{t('affinity.outOf', { target: affinity.target })}</small></> : <small>{t('affinity.pending')}</small>}
      </div>
      {!hidden && <div className="videocall__affinity-track" aria-hidden="true">
        <i style={{ width: `${progress}%` }} />
        <span className="videocall__affinity-pointer" style={{ left: `clamp(9px, ${progress}%, calc(100% - 9px))` }}>
          <Icon name="favorite" size={10} filled />
        </span>
        <span className="videocall__affinity-goal"><Icon name="favorite" size={11} filled /></span>
      </div>}
      {affinity?.lastTurn && (
        <span key={affinity.lastTurn.turnNo} className={`videocall__affinity-delta${delta < 0 ? ' is-negative' : ''}`}>
          {t('affinity.turn', { n: affinity.lastTurn.turnNo })} · {deltaLabel}
        </span>
      )}
    </div>
  )
}


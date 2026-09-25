import { useCallback, useEffect, useRef, useState, type MutableRefObject, type PointerEvent as ReactPointerEvent } from 'react'
import type { StageIntroPanel } from '../api/types'
import { useDragScroll } from '../hooks/useDragScroll'
import { useLocale } from '../i18n/LocaleProvider'
import './StageIntroPanels.css'

/**
 * 통화 직전 웹툰 인트로 — 카톡 대화 기록을 훑듯 독백(속마음 말풍선)과 장면 사진을
 * 아래로 내리며 읽는다. 서버 `intro_panels` 의 렌더러다(iOS·AND 가 따라갈 기준 구현).
 *
 * 연출 규칙 둘:
 *  - 스무스한 스크롤 등장이 아니라, 내리는 동작마다 다음 패널이 **툭** 하고 나타난다
 *    (카톡 메시지가 도착하는 느낌 — 짧은 팝, 살짝 튀었다가 자리 잡는다).
 *  - **모르는 `type` 은 조용히 건너뛴다.** 서버가 패널 종류를 늘려도 구버전 앱이
 *    깨지지 않는 계약이고, 그래서 콘텐츠·형식 변경에 앱 재심사가 필요 없다.
 */
interface StageIntroPanelsProps {
  panels: StageIntroPanel[]
  /** 전부 읽었는지 — 부모(시트)가 시작 버튼 활성화에 쓴다. */
  onProgress?: (done: boolean) => void
  /** 부모 버튼이 "다음"을 대신 누를 수 있게 내보내는 손잡이. */
  revealRef?: MutableRefObject<(() => void) | null>
}

const KNOWN_TYPES = new Set(['MONOLOGUE', 'PHOTO', 'TRANSITION'])

export function StageIntroPanels({ panels, onProgress, revealRef }: StageIntroPanelsProps) {
  const { t } = useLocale()
  const known = panels.filter((panel) => KNOWN_TYPES.has(panel.type))
  const [shown, setShown] = useState(0)
  const scroller = useRef<HTMLDivElement>(null)
  const mouseDragY = useRef<number | null>(null)
  const dragScroll = useDragScroll<HTMLDivElement>('y')
  // "툭, 툭" 리듬의 두 축: 잠금(쿨다운) + 스크롤 누적량. 트랙패드는 관성으로 wheel 이벤트를
  // 수십 개 뿌리므로, 잠금만으로는 주르륵 쏟아진다 — 잠금 중 델타는 버리고, 풀린 뒤
  // 새로 THRESHOLD 만큼 쌓여야 다음 패널이 뜬다.
  const lock = useRef(false)
  const acc = useRef(0)
  const touchY = useRef(0)
  const done = shown >= known.length

  useEffect(() => { onProgress?.(done) }, [done, onProgress])

  // 첫 패널 하나만 도착시킨다. 두 개를 타이머로 연달아 넣으면 사용자가 읽거나
  // 드래그하는 도중 목록 기준점이 바뀌어 화면이 튀는 것처럼 보인다.
  useEffect(() => {
    const total = panels.filter((panel) => KNOWN_TYPES.has(panel.type)).length
    const first = setTimeout(() => setShown((count) => Math.max(count, Math.min(1, total))), 300)
    return () => { clearTimeout(first) }
  }, [panels])

  // 사진은 열리는 순간 전부 미리 받는다(단계당 몇 장 안 된다) — 패널이 "툭" 뜰 때
  // 이미 그려져 있어야 한다. lazy 는 스크롤 컨테이너 안에서 로드를 시작하지 않아 금지.
  useEffect(() => {
    for (const panel of panels) {
      if (panel.type === 'PHOTO' && panel.image) new Image().src = panel.image
    }
  }, [panels])

  const reveal = useCallback(() => {
    if (lock.current) return
    lock.current = true
    acc.current = 0
    setShown((count) => Math.min(count + 1, known.length))
    // 팝 하나를 읽고 다음을 기대할 만큼 잠근다.
    setTimeout(() => { lock.current = false }, 360)
  }, [known.length])

  // 새 패널이 컨테이너를 넘긴 뒤에만 아래로 부드럽게 이동한다. 목록 전체에 높이 기반
  // transform을 주지 않으므로 이미지 로드나 첫 드래그 때 가로·세로 위치가 튀지 않는다.
  useEffect(() => {
    const node = scroller.current
    if (!node || shown <= 1) return
    const frame = requestAnimationFrame(() => {
      const bottom = Math.max(0, node.scrollHeight - node.clientHeight)
      if (bottom > node.scrollTop) node.scrollTo({ top: bottom, behavior: 'smooth' })
    })
    return () => cancelAnimationFrame(frame)
  }, [shown])

  /** 잠금 중의 스크롤은 버린다 — 관성으로 쌓인 양이 다음 팝을 앞당기지 않게. */
  const pump = useCallback((delta: number) => {
    if (lock.current) return
    acc.current += delta
    if (acc.current >= 90) reveal()
  }, [reveal])

  useEffect(() => {
    if (revealRef) revealRef.current = reveal
    return () => { if (revealRef) revealRef.current = null }
  }, [reveal, revealRef])

  // 패널 목록이 갈리면(다른 스테이지) 처음부터 — 렌더 중 파생 상태 리셋 패턴.
  const [prevPanels, setPrevPanels] = useState(panels)
  if (prevPanels !== panels) {
    setPrevPanels(panels)
    setShown(0)
  }

  const finishMouseDrag = (event: ReactPointerEvent<HTMLDivElement>) => {
    const startY = mouseDragY.current
    mouseDragY.current = null
    dragScroll.onPointerUp(event)
    if (event.pointerType === 'mouse' && startY !== null && startY - event.clientY >= 48 && !done) reveal()
  }

  return (
    <div
      className="intro-panels"
      ref={scroller}
      onPointerDown={(event) => {
        if (event.pointerType === 'mouse') mouseDragY.current = event.clientY
        dragScroll.onPointerDown(event)
      }}
      onPointerMove={dragScroll.onPointerMove}
      onPointerUp={finishMouseDrag}
      onPointerCancel={(event) => {
        mouseDragY.current = null
        dragScroll.onPointerCancel(event)
      }}
      onClickCapture={dragScroll.onClickCapture}
      data-drag-scroll-root="true"
      data-dragging={dragScroll['data-dragging']}
      data-drag-scroll-axis="y"
      onWheel={(event) => { if (event.deltaY > 0 && !done) pump(event.deltaY) }}
      onTouchStart={(event) => { touchY.current = event.touches[0].clientY }}
      onTouchMove={(event) => {
        const y = event.touches[0].clientY
        if (touchY.current - y > 0 && !done) pump(touchY.current - y)
        touchY.current = y
      }}
    >
      <div className="intro-panels__list">
        {known.slice(0, shown).map((panel) => (
          <IntroPanel key={panel.no} panel={panel} />
        ))}
      </div>
      {!done && shown > 0 && <p className="intro-panels__hint">{t('아래로 내려서 계속')}</p>}
    </div>
  )
}

function IntroPanel({ panel }: { panel: StageIntroPanel }) {
  const { t } = useLocale()
  if (panel.type === 'PHOTO') {
    return (
      <figure className="intro-panels__photo">
        {panel.image && <img src={panel.image} alt={panel.text ?? ''} decoding="async" />}
        {panel.text && <figcaption>{panel.text}</figcaption>}
      </figure>
    )
  }
  if (panel.type === 'TRANSITION') {
    return <p className="intro-panels__transition">{panel.text}</p>
  }
  return (
    <div className="intro-panels__mono">
      <p className="intro-panels__mono-bubble">{panel.text}</p>
      <span className="intro-panels__mono-tail">{t('속마음')}</span>
    </div>
  )
}

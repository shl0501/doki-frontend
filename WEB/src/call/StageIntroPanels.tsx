import { useEffect, useLayoutEffect, useMemo, useRef, useState, type MouseEvent } from 'react'
import type { StageIntroPanel } from '../api/types'
import { useDragScroll } from '../hooks/useDragScroll'
import { useLocale } from '../i18n/LocaleProvider'
import { availableStoryPanels, knownStoryPanels } from './stageIntroFlow'
import './StageIntroPanels.css'

interface StageIntroPanelsProps {
  panels: StageIntroPanel[]
  characterName?: string
  isActive?: boolean
  onProgress?: (done: boolean) => void
}
/** Local story choices never create chat turns, consume credit or settle a stage. */
/** 한 글자가 써지는 간격(ms). 대화가 '줄줄줄' 써지는 속도다. */
const TYPE_MS = 30

export function StageIntroPanels({ panels, characterName = '', isActive = true, onProgress }: StageIntroPanelsProps) {
  const { t } = useLocale()
  const scroller = useRef<HTMLDivElement>(null)
  const follows = useRef(true)
  const scrollingUntil = useRef(0)
  const drag = useDragScroll<HTMLDivElement>('y')
  const progress = useRef(onProgress)
  const [selected, setSelected] = useState<Record<number, string>>({})
  const [revealed, setRevealed] = useState(1)
  const [typed, setTyped] = useState<Record<string, number>>({})
  const [loadedPhotos, setLoadedPhotos] = useState<Record<number, boolean>>({})
  const [paused, setPaused] = useState(false)
  const [zoom, setZoom] = useState<StageIntroPanel | null>(null)
  const [pressedChoice, setPressedChoice] = useState<string | null>(null)
  const choiceTimer = useRef<ReturnType<typeof setTimeout> | null>(null)
  const photoTrigger = useRef<HTMLButtonElement | null>(null)
  const zoomClose = useRef<HTMLButtonElement>(null)
  const known = useMemo(() => knownStoryPanels(panels), [panels])
  const available = useMemo(() => availableStoryPanels(panels, selected), [panels, selected])
  const interactive = known.some(p => ['MESSAGE', 'CHOICE', 'ARRIVAL'].includes(p.type))
  const count = interactive ? Math.min(revealed, available.length) : available.length
  const visible = available.slice(0, count)
  const last = visible.at(-1)
  const response = last?.type === 'CHOICE' ? last.choices?.find(c => c.id === selected[last.no]) : null
  // 대화 화면의 글은 전부 한 글자씩 써진다 — 상대 메시지·내 생각·상황 설명·선택의 반응.
  const activeText = !interactive || !last ? null
    : last.type === 'MESSAGE' ? { key: `message-${last.no}`, text: last.text ?? '' }
    : last.type === 'MONOLOGUE' ? { key: `thought-${last.no}`, text: last.text ?? '' }
    : last.type === 'TRANSITION' ? { key: `context-${last.no}`, text: last.text ?? '' }
    : response ? { key: `response-${last.no}`, text: response.response } : null
  // 효과가 객체가 아니라 값에 묶이도록 풀어 둔다(객체는 렌더마다 새로 만들어진다).
  const activeKey = activeText?.key ?? null
  const letters = Array.from(activeText?.text ?? '')
  const cursor = activeKey ? typed[activeKey] ?? 0 : 0
  const typing = activeKey !== null && cursor < letters.length
  const ready = count === known.length && available.length === known.length && !typing && known.every(p => p.type !== 'CHOICE' || p.choices?.some(c => c.id === selected[p.no]))
  const contentKey = JSON.stringify(panels)
  useEffect(() => { progress.current = onProgress }, [onProgress])
  useEffect(() => {
    if (choiceTimer.current) clearTimeout(choiceTimer.current)
    setSelected({}); setTyped({}); setLoadedPhotos({}); setRevealed(1); setPaused(false); setPressedChoice(null); follows.current = true
    if (scroller.current) scroller.current.scrollTop = 0
    progress.current?.(false)
  }, [contentKey])
  // Keep the indicator brief; leave enough time to read each completed beat.
  useEffect(() => {
    if (!isActive || paused || activeKey === null || !typing) return
    let timer: ReturnType<typeof setTimeout>
    const key = activeKey, length = letters.length
    const reduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches
    const tick = () => {
      if (document.hidden) { timer = setTimeout(tick, 80); return }
      setTyped(previous => ({ ...previous, [key]: reduced ? length : Math.min((previous[key] ?? 0) + 1, length) }))
    }
    timer = setTimeout(tick, reduced ? 0 : cursor === 0 ? 80 : Math.max(14, Math.min(TYPE_MS, 1800 / Math.max(letters.length, 1))))
    return () => clearTimeout(timer)
  }, [isActive, paused, activeKey, typing, cursor, letters.length])
  useEffect(() => {
    if (!isActive || !interactive || count >= available.length || paused || typing) return
    let timer: ReturnType<typeof setTimeout>
    const reduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches
    // The pause after a photo starts only when the image has loaded (or failed).
    if (last?.type === 'PHOTO' && !loadedPhotos[last.no]) {
      timer = setTimeout(() => setLoadedPhotos(previous => ({ ...previous, [last.no]: true })), 5000)
      return () => clearTimeout(timer)
    }
    // 글은 써지는 동안 이미 읽힌다. 다 써진 뒤에는 짧게만 머문다.
    let remaining = last?.type === 'PHOTO' ? 850
      : last?.type === 'MONOLOGUE' || last?.type === 'TRANSITION' ? 550
      : last?.type === 'MESSAGE' || last?.type === 'CHOICE' ? 500 : 500
    const interval = reduced ? 30 : 50
    // 시각은 타이머 안에서만 읽는다. 첫 틱은 기다린 간격만큼 흐른 것으로 친다.
    let previousTime: number | null = null
    const tick = () => {
      const now = performance.now()
      if (!document.hidden) remaining -= Math.min(previousTime === null ? interval : now - previousTime, 100)
      previousTime = now
      if (remaining <= 0) setRevealed(v => v + 1)
      else timer = setTimeout(tick, interval)
    }
    timer = setTimeout(tick, interval)
    return () => clearTimeout(timer)
  }, [isActive, interactive, count, available, paused, typing, last?.no, last?.type, last?.text, loadedPhotos])
  useLayoutEffect(() => {
    const root = scroller.current
    if (!root) return
    const resize = new ResizeObserver(() => root.style.setProperty('--story-viewport-height', `${root.clientHeight}px`))
    resize.observe(root)
    return () => resize.disconnect()
  }, [])
  useLayoutEffect(() => {
    const root = scroller.current
    if (!follows.current || !root || !isActive) return
    const photo = last?.type === 'PHOTO' ? root.querySelector<HTMLElement>(`[data-photo="${last.no}"]`) : null
    const top = photo ? root.scrollTop + photo.getBoundingClientRect().top - root.getBoundingClientRect().top - 16 : root.scrollHeight
    const smooth = !window.matchMedia('(prefers-reduced-motion: reduce)').matches && !typing
    scrollingUntil.current = performance.now() + (smooth ? 750 : 80)
    root.scrollTo({ top, behavior: smooth ? 'smooth' : 'instant' })
  }, [count, selected, typed, isActive, loadedPhotos, last?.no, last?.type, typing])
  useEffect(() => {
    if (isActive && ready) progress.current?.(true)
  }, [isActive, ready, contentKey])
  useEffect(() => {
    if (!zoom) return
    zoomClose.current?.focus()
    const keyboard = (event: KeyboardEvent) => {
      if (event.key === 'Escape') { event.preventDefault(); event.stopPropagation(); setZoom(null) }
      if (event.key === 'Tab') { event.preventDefault(); zoomClose.current?.focus() }
    }
    window.addEventListener('keydown', keyboard, true)
    return () => { window.removeEventListener('keydown', keyboard, true); photoTrigger.current?.focus() }
  }, [zoom])
  const choose = (panel: StageIntroPanel, id: string) => {
    if (!panel.choices?.some(c => c.id === id) || selected[panel.no] || pressedChoice) return
    follows.current = true
    const key = `${panel.no}-${id}`
    setPressedChoice(key)
    choiceTimer.current = setTimeout(() => {
      setSelected(previous => previous[panel.no] ? previous : { ...previous, [panel.no]: id })
      setPressedChoice(null)
    }, window.matchMedia('(prefers-reduced-motion: reduce)').matches ? 0 : 210)
  }
  // 상대 메시지는 입력 중 표시(…)로 시작한다. 내 생각·상황 설명은 표시 없이 바로 써진다.
  // 지나간 패널은 키가 활성이 아니어도 typed 에 끝까지 남아 있어 전문이 보인다.
  const typedText = (key: string, text: string, dots: boolean) => {
    const n = typed[key] ?? (interactive ? 0 : Infinity)
    const characters = Array.from(text)
    return <><span className="intro-panels__sr-text">{text}</span><span aria-hidden="true" data-typed-message={key} data-complete={n >= characters.length}>
      {n === 0 && characters.length && dots ? <span className="intro-panels__typing"><i/><i/><i/></span> : characters.slice(0, n).join('')}
    </span></>
  }
  const messageText = (key: string, text: string) => typedText(key, text, true)
  /**
   * 화면 누르기(버튼 제외) — 한 번에 한 걸음. 오른쪽: 써지는 글은 끝까지, 다 써졌으면 다음 글로
   * (지난 글을 보던 중이면 지금 글로 돌아온다). 왼쪽: 위로 올려 지난 글을 본다 — 그동안 화면이
   * 새 글을 따라 내려가지 않는다. 끌어서 스크롤한 것은 `useDragScroll` 이 클릭으로 치지 않는다.
   */
  const onTap = (event: MouseEvent<HTMLDivElement>) => {
    const root = scroller.current
    if (!interactive || !isActive || !root) return
    if ((event.target as Element).closest('button,a')) return
    const smooth = !window.matchMedia('(prefers-reduced-motion: reduce)').matches
    const frame = root.getBoundingClientRect()
    if (event.clientX - frame.left < frame.width / 2) {
      follows.current = false
      scrollingUntil.current = performance.now() + (smooth ? 750 : 80)
      root.scrollBy({ top: -Math.round(root.clientHeight * 0.6), behavior: smooth ? 'smooth' : 'instant' })
      return
    }
    if (!follows.current) {
      follows.current = true
      scrollingUntil.current = performance.now() + (smooth ? 750 : 80)
      root.scrollTo({ top: root.scrollHeight, behavior: smooth ? 'smooth' : 'instant' })
      return
    }
    if (paused) return
    if (typing && activeKey) { setTyped(previous => ({ ...previous, [activeKey]: letters.length })); return }
    if (count < available.length) setRevealed(v => v + 1)
  }
  const photoCount = known.filter(p => p.type === 'PHOTO').length
  return <div className={`intro-story ${interactive ? 'intro-story--interactive' : ''}`}>
    {interactive && <div className="intro-story__status"><span>{known.some(p => p.type === 'MESSAGE') ? t('storyIntro.contact') : t('storyIntro.perspective')}</span><button aria-label={t(paused ? 'storyIntro.resume' : 'storyIntro.pause')} onClick={() => setPaused(v => !v)}>{paused ? '▷' : 'Ⅱ'}</button></div>}
    <div className="intro-panels" ref={scroller} {...drag} tabIndex={0} role="region" aria-label={t('call.story')} onClick={onTap} onWheel={() => { scrollingUntil.current = 0 }} onTouchStart={() => { scrollingUntil.current = 0 }} onScroll={() => { if (performance.now() < scrollingUntil.current) return; const n = scroller.current!; const photo = last?.type === 'PHOTO' ? n.querySelector(`[data-photo="${last.no}"]`) : null; const photoTop = photo ? photo.getBoundingClientRect().top - n.getBoundingClientRect().top : -100; follows.current = n.scrollHeight - n.scrollTop - n.clientHeight < 90 || (photoTop >= 0 && photoTop < 35) }}>
      <div className="intro-panels__list">
        {visible.map(panel => {
          if (panel.type === 'PHOTO') return <figure className="intro-panels__photo" data-photo={panel.no} data-loaded={!!loadedPhotos[panel.no]} key={panel.no}>
            {interactive && <span className="intro-panels__photo-index">{t('storyIntro.photo')} · {known.filter(p => p.type === 'PHOTO' && p.no <= panel.no).length} / {photoCount}</span>}
            <button className="intro-panels__image" aria-label={t('storyIntro.zoom')} onClick={e => { photoTrigger.current = e.currentTarget; setZoom(panel) }}>{panel.image && <img src={panel.image} alt={panel.text ?? ''} decoding="async" onLoad={() => setLoadedPhotos(previous => ({ ...previous, [panel.no]: true }))} onError={() => setLoadedPhotos(previous => ({ ...previous, [panel.no]: true }))}/>}<span>↗</span></button>
            {panel.text && <figcaption>{panel.text}</figcaption>}</figure>
          if (panel.type === 'MESSAGE') return <div className="intro-panels__message" key={panel.no}><span>{characterName}</span><p>{messageText(`message-${panel.no}`, panel.text ?? '')}</p></div>
          if (panel.type === 'CHOICE') {
            const answer = panel.choices?.find(c => c.id === selected[panel.no])
            return <div className="intro-panels__choice" key={panel.no}>{answer ? <><p className="intro-panels__reply">{answer.text}</p><div className={answer.response_type === 'MONOLOGUE' ? 'intro-panels__thought' : 'intro-panels__message'}><span>{answer.response_type === 'MONOLOGUE' ? t('storyIntro.thought') : characterName}</span><p>{answer.response_type === 'MONOLOGUE' ? typedText(`response-${panel.no}`, answer.response, false) : messageText(`response-${panel.no}`, answer.response)}</p></div></> : <><span>{panel.text}</span>{panel.choices?.map(c => <button className={pressedChoice === `${panel.no}-${c.id}` ? 'is-pressed' : ''} key={c.id} disabled={paused || !!pressedChoice} onClick={() => choose(panel, c.id)}><span className="intro-panels__choice-sparkle" aria-hidden="true">✧</span>{c.text}<span>↗</span></button>)}</>}</div>
          }
          if (panel.type === 'ARRIVAL') return <div className="intro-panels__destination" key={panel.no}><span>{panel.label}</span><p>{t('storyIntro.together')}</p></div>
          if (panel.type === 'TRANSITION') return <div className="intro-panels__narrative" key={panel.no}><span>{t('storyIntro.sceneContext')}</span><p>{typedText(`context-${panel.no}`, panel.text ?? '', false)}</p></div>
          return <div className={interactive ? 'intro-panels__thought' : 'intro-panels__mono'} key={panel.no}><span className="intro-panels__mono-tail">{t('storyIntro.innerMonologue')}</span><p className={interactive ? '' : 'intro-panels__mono-bubble'}>{interactive ? typedText(`thought-${panel.no}`, panel.text ?? '', false) : panel.text}</p></div>
        })}
        {!ready && interactive && <div className="intro-panels__waiting">{paused ? t('storyIntro.paused') : !typing && available.length === count ? t('storyIntro.choose') : ''}</div>}
        <div className="intro-panels__end" aria-hidden="true"/>
      </div>
    </div>
    {zoom && <div className="intro-story__zoom" role="dialog" aria-modal="true" aria-label={t('storyIntro.zoom')}><button ref={zoomClose} onClick={() => setZoom(null)} aria-label={t('common.close')}>×</button><img src={zoom.image ?? ''} alt={zoom.text ?? ''}/><p>{zoom.text}</p></div>}
  </div>
}

import { useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react'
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
export function StageIntroPanels({ panels, characterName = '', isActive = true, onProgress }: StageIntroPanelsProps) {
  const { t } = useLocale()
  const scroller = useRef<HTMLDivElement>(null)
  const end = useRef<HTMLDivElement>(null)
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
  const photoTrigger = useRef<HTMLButtonElement | null>(null)
  const zoomClose = useRef<HTMLButtonElement>(null)
  const known = useMemo(() => knownStoryPanels(panels), [panels])
  const available = useMemo(() => availableStoryPanels(panels, selected), [panels, selected])
  const interactive = known.some(p => ['MESSAGE', 'CHOICE', 'ARRIVAL'].includes(p.type))
  const count = interactive ? Math.min(revealed, available.length) : available.length
  const visible = available.slice(0, count)
  const last = visible.at(-1)
  const response = last?.type === 'CHOICE' ? last.choices?.find(c => c.id === selected[last.no]) : null
  const activeText = last?.type === 'MESSAGE' ? { key: `message-${last.no}`, text: last.text ?? '' }
    : response && response.response_type !== 'MONOLOGUE' ? { key: `response-${last!.no}`, text: response.response } : null
  // 효과가 객체가 아니라 값에 묶이도록 풀어 둔다(객체는 렌더마다 새로 만들어진다).
  const activeKey = activeText?.key ?? null
  const letters = Array.from(activeText?.text ?? '')
  const cursor = activeKey ? typed[activeKey] ?? 0 : 0
  const typing = activeKey !== null && cursor < letters.length
  const ready = count === known.length && available.length === known.length && !typing && known.every(p => p.type !== 'CHOICE' || p.choices?.some(c => c.id === selected[p.no]))
  const contentKey = JSON.stringify(panels)
  useEffect(() => { progress.current = onProgress }, [onProgress])
  useEffect(() => {
    setSelected({}); setTyped({}); setLoadedPhotos({}); setRevealed(1); setPaused(false); follows.current = true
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
    timer = setTimeout(tick, reduced ? 0 : cursor === 0 ? 120 : 30)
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
    let remaining = last?.type === 'PHOTO' ? 1000
      : last?.type === 'MONOLOGUE' || last?.type === 'TRANSITION' ? Math.min(3600, Math.max(2000, Array.from(last.text ?? '').length * 40 + 800))
      : last?.type === 'MESSAGE' || last?.type === 'CHOICE' ? 1000 : 800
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
    const root = scroller.current, sentinel = end.current
    if (!isActive || !root || !sentinel || !ready) return
    let completed = false
    const observer = new IntersectionObserver(([entry]) => {
      if (!completed && entry.isIntersecting && entry.intersectionRatio >= 1) {
        completed = true; progress.current?.(true)
      }
    }, { root, threshold: 1 })
    observer.observe(sentinel)
    return () => observer.disconnect()
  }, [isActive, ready])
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
    if (!panel.choices?.some(c => c.id === id)) return
    follows.current = true
    setSelected(previous => previous[panel.no] ? previous : { ...previous, [panel.no]: id })
  }
  const messageText = (key: string, text: string) => {
    const n = typed[key] ?? 0
    const characters = Array.from(text)
    return <><span className="intro-panels__sr-text">{text}</span><span aria-hidden="true" data-typed-message={key} data-complete={n >= characters.length}>
      {n === 0 && characters.length ? <span className="intro-panels__typing"><i/><i/><i/></span> : characters.slice(0, n).join('')}
    </span></>
  }
  const photoCount = known.filter(p => p.type === 'PHOTO').length
  return <div className={`intro-story ${interactive ? 'intro-story--interactive' : ''}`}>
    {interactive && <div className="intro-story__status"><span>{known.some(p => p.type === 'MESSAGE') ? t('storyIntro.contact') : t('storyIntro.perspective')}</span><button aria-label={t(paused ? 'storyIntro.resume' : 'storyIntro.pause')} onClick={() => setPaused(v => !v)}>{paused ? '▷' : 'Ⅱ'}</button></div>}
    <div className="intro-panels" ref={scroller} {...drag} tabIndex={0} role="region" aria-label={t('이야기')} onWheel={() => { scrollingUntil.current = 0 }} onTouchStart={() => { scrollingUntil.current = 0 }} onScroll={() => { if (performance.now() < scrollingUntil.current) return; const n = scroller.current!; const photo = last?.type === 'PHOTO' ? n.querySelector(`[data-photo="${last.no}"]`) : null; const photoTop = photo ? photo.getBoundingClientRect().top - n.getBoundingClientRect().top : -100; follows.current = n.scrollHeight - n.scrollTop - n.clientHeight < 90 || (photoTop >= 0 && photoTop < 35) }}>
      <div className="intro-panels__list">
        {visible.map(panel => {
          if (panel.type === 'PHOTO') return <figure className="intro-panels__photo" data-photo={panel.no} data-loaded={!!loadedPhotos[panel.no]} key={panel.no}>
            {interactive && <span className="intro-panels__photo-index">{t('storyIntro.photo')} · {known.filter(p => p.type === 'PHOTO' && p.no <= panel.no).length} / {photoCount}</span>}
            <button className="intro-panels__image" aria-label={t('storyIntro.zoom')} onClick={e => { photoTrigger.current = e.currentTarget; setZoom(panel) }}>{panel.image && <img src={panel.image} alt={panel.text ?? ''} decoding="async" onLoad={() => setLoadedPhotos(previous => ({ ...previous, [panel.no]: true }))} onError={() => setLoadedPhotos(previous => ({ ...previous, [panel.no]: true }))}/>}<span>↗</span></button>
            {panel.text && <figcaption>{panel.text}</figcaption>}</figure>
          if (panel.type === 'MESSAGE') return <div className="intro-panels__message" key={panel.no}><span>{characterName}</span><p>{messageText(`message-${panel.no}`, panel.text ?? '')}</p></div>
          if (panel.type === 'CHOICE') {
            const answer = panel.choices?.find(c => c.id === selected[panel.no])
            return <div className="intro-panels__choice" key={panel.no}>{answer ? <><p className="intro-panels__reply">{answer.text}</p><div className={answer.response_type === 'MONOLOGUE' ? 'intro-panels__thought' : 'intro-panels__message'}><span>{answer.response_type === 'MONOLOGUE' ? t('storyIntro.thought') : characterName}</span><p>{answer.response_type === 'MONOLOGUE' ? answer.response : messageText(`response-${panel.no}`, answer.response)}</p></div></> : <><span>{panel.text}</span>{panel.choices?.map(c => <button key={c.id} disabled={paused} onClick={() => choose(panel, c.id)}>{c.text}<span>↑</span></button>)}</>}</div>
          }
          if (panel.type === 'ARRIVAL') return <div className="intro-panels__destination" key={panel.no}><span>{panel.label}</span><p>{t('storyIntro.together')}</p></div>
          if (panel.type === 'TRANSITION') return <div className="intro-panels__narrative" key={panel.no}><span>{t('storyIntro.sceneContext')}</span><p>{panel.text}</p></div>
          return <div className={interactive ? 'intro-panels__thought' : 'intro-panels__mono'} key={panel.no}><span className="intro-panels__mono-tail">{t('storyIntro.innerMonologue')}</span><p className={interactive ? '' : 'intro-panels__mono-bubble'}>{panel.text}</p></div>
        })}
        {!ready && interactive && <div className="intro-panels__waiting">{paused ? t('storyIntro.paused') : !typing && available.length === count ? t('storyIntro.choose') : ''}</div>}
        <div ref={end} className="intro-panels__end" aria-hidden="true"/>
      </div>
    </div>
    {zoom && <div className="intro-story__zoom" role="dialog" aria-modal="true" aria-label={t('storyIntro.zoom')}><button ref={zoomClose} onClick={() => setZoom(null)} aria-label={t('닫기')}>×</button><img src={zoom.image ?? ''} alt={zoom.text ?? ''}/><p>{zoom.text}</p></div>}
  </div>
}

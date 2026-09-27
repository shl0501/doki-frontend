import { useEffect, useRef } from 'react'
import type { StageIntroPanel } from '../api/types'
import { useDragScroll } from '../hooks/useDragScroll'
import { useLocale } from '../i18n/LocaleProvider'
import './StageIntroPanels.css'

interface StageIntroPanelsProps {
  panels: StageIntroPanel[]
  onProgress?: (done: boolean) => void
}

/** 자연스러운 세로 스크롤. 완료는 마지막 줄이 보였을 때만 전달한다. */
export function StageIntroPanels({ panels, onProgress }: StageIntroPanelsProps) {
  const { t } = useLocale()
  const scroller = useRef<HTMLDivElement>(null)
  const end = useRef<HTMLDivElement>(null)
  const drag = useDragScroll<HTMLDivElement>('y')
  const progress = useRef(onProgress)
  useEffect(() => { progress.current = onProgress }, [onProgress])
  const contentKey = JSON.stringify(panels)
  useEffect(() => {
    const root = scroller.current, sentinel = end.current
    if (!root || !sentinel) return
    root.scrollTop = 0
    progress.current?.(false)
    let completed = false
    const observer = new IntersectionObserver(([entry]) => {
      if (!completed && entry.isIntersecting && entry.intersectionRatio >= 1) {
        completed = true
        progress.current?.(true)
      }
    }, { root, threshold: 1 })
    observer.observe(sentinel)
    return () => observer.disconnect()
  }, [contentKey])

  return <div className="intro-panels" ref={scroller} {...drag} tabIndex={0} role="region" aria-label={t('이야기')}>
    <div className="intro-panels__list">
      {panels.filter((p) => ['MONOLOGUE', 'PHOTO', 'TRANSITION'].includes(p.type)).map((p) => {
        if (p.type === 'PHOTO') return <figure className="intro-panels__photo" key={p.no}>
          <div className="intro-panels__image">{p.image && <img src={p.image} alt={p.text ?? ''} decoding="async" onError={(e) => { e.currentTarget.style.opacity = '0' }} />}</div>
        </figure>
        if (p.type === 'TRANSITION') return <p className="intro-panels__transition" key={p.no}>{p.text}</p>
        return <div className="intro-panels__mono" key={p.no}>
          <p className="intro-panels__mono-bubble">{p.text}</p><span className="intro-panels__mono-tail">{t('속마음')}</span>
        </div>
      })}
      <div ref={end} className="intro-panels__end" aria-hidden="true" />
    </div>
  </div>
}

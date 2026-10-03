import { useEffect, useId, useMemo, useRef, useState } from 'react'
import { createPortal } from 'react-dom'
import { Icon } from '../components/Icon'
import type { StageIntroPage, StageIntroPanel } from '../api/types'
import type { CallStage } from '../domain/callStage'
import { callStoryline } from '../domain/callStoryline'
import { StageIntroPanels } from './StageIntroPanels'
import { useLocale } from '../i18n/LocaleProvider'
import './CallStorylineSheet.css'

export type StoryPhase = 'cover' | 'prologue' | 'story' | 'arrival'
interface CallStorylineSheetProps {
  open: boolean
  stage: CallStage | null
  characterName: string
  serverStory?: string | null
  introPages?: StageIntroPage[]
  introPanels?: StageIntroPanel[]
  stagePhoto?: string | null
  stageVideo?: string | null
  onStart: () => void
  onClose: () => void
  onPhaseChange?: (phase: StoryPhase) => void
}

/** A fresh stage starts at its cover. Going back within the story preserves its choices. */
export function CallStorylineSheet(props: CallStorylineSheetProps) {
  if (!props.open || !props.stage || !(props.stage.isUnlocked || props.stage.isCleared)) return null
  const key = JSON.stringify([props.characterName, props.stage.index, props.introPanels, props.introPages, props.serverStory])
  return <StorylineDialog key={key} {...props} stage={props.stage} />
}
function StorylineDialog(props: CallStorylineSheetProps & { stage: CallStage }) {
  const { stage, characterName, onClose, onStart, onPhaseChange } = props
  const { t } = useLocale()
  const dialog = useRef<HTMLDialogElement>(null)
  const back = useRef<HTMLButtonElement>(null)
  const titleId = useId()
  const started = useRef(false)
  const [finished, setFinished] = useState(false)
  const panels = useMemo<StageIntroPanel[]>(() => {
    if (props.introPanels?.length) return [...props.introPanels].sort((a, b) => a.no - b.no)
    let lines: string[]
    if (props.introPages?.length) lines = [...props.introPages].sort((a, b) => a.page - b.page).map(p => [p.title, p.body].filter(Boolean).join('\n'))
    else if (props.serverStory?.trim()) lines = props.serverStory.split('\n\n').filter(Boolean)
    else {
      const story = callStoryline(stage.index, characterName)
      lines = [story.logline, ...story.beats]
    }
    return lines.map((text, no) => ({ no, type: 'MONOLOGUE', text }))
  }, [props.introPanels, props.introPages, props.serverStory, stage.index, characterName])
  const presentation = panels.find(p => p.presentation)?.presentation
  const prologue = useMemo(() => (presentation?.prologue_panel_nos ?? []).flatMap(no => panels.filter(p => p.no === no && p.type === 'MONOLOGUE')), [presentation, panels])
  const feed = useMemo(() => panels.filter(p => !prologue.some(intro => intro.no === p.no)), [panels, prologue])
  const [phase, setPhase] = useState<StoryPhase>(() => presentation ? 'cover' : 'story')
  const [introIndex, setIntroIndex] = useState(0)
  const arrival = panels.find(p => p.type === 'ARRIVAL')
  const firstPhoto = panels.find(p => p.type === 'PHOTO')?.image ?? props.stagePhoto
  const lastPhoto = [...panels].reverse().find(p => p.type === 'PHOTO')?.image ?? props.stagePhoto
  const inner = !feed.some(p => p.type === 'MESSAGE')
  const startMeeting = () => {
    if (!stage.isPlayable || started.current) return
    started.current = true
    onStart()
  }
  const goBack = () => {
    if (phase === 'arrival') setPhase('story')
    else if (phase === 'story' && presentation && prologue.length) { setIntroIndex(prologue.length - 1); setPhase('prologue') }
    else if (phase === 'prologue' && introIndex > 0) setIntroIndex(v => v - 1)
    else if (phase === 'prologue') setPhase('cover')
    else onClose()
  }
  const beginStory = () => { setIntroIndex(0); setPhase(prologue.length ? 'prologue' : 'story') }
  useEffect(() => { onPhaseChange?.(phase) }, [phase, onPhaseChange])
  useEffect(() => {
    const node = dialog.current!
    const trigger = document.activeElement
    const overflow = document.body.style.overflow
    document.body.style.overflow = 'hidden'
    node.showModal()
    back.current?.focus({ preventScroll: true })
    return () => {
      node.close()
      document.body.style.overflow = overflow
      if (trigger instanceof HTMLElement && trigger.isConnected) trigger.focus({ preventScroll: true })
    }
  }, [])
  return createPortal(
    <dialog ref={dialog} data-phase={phase} className={`storyline-dialog ${arrival ? 'storyline-dialog--meeting' : ''}`} aria-labelledby={titleId}
      onCancel={e => { e.preventDefault(); goBack() }}>
      <nav className="storyline__navigation" aria-label={t('이야기')}>
        <button ref={back} type="button" aria-label={t('뒤로가기')} onClick={goBack}><svg width="24" height="24" viewBox="0 0 24 24" fill="none" aria-hidden="true"><path d="M15 5l-7 7 7 7" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" /></svg></button>
        <h2 id={titleId}>{phase === 'prologue' ? presentation?.place : characterName}</h2><span aria-hidden="true" />
      </nav>
      <div className="storyline__reading">
        <div className="storyline__feed" hidden={phase !== 'story'}>
          <StageIntroPanels panels={feed} characterName={characterName} isActive={phase === 'story'} onProgress={setFinished} />
        </div>
        {phase === 'cover' && presentation && <section className="storyline__cover" aria-label={t('storyIntro.cover')}>
          {firstPhoto && <img src={firstPhoto} alt=""/>}<div className="storyline__cover-shade"/>
          <div className="storyline__cover-top"><span className="storyline__brand">ping<span>.</span></span><span>{characterName} · {String(stage.index).padStart(2, '0')}</span></div>
          <div className="storyline__cover-copy"><span>{presentation.relationship}</span><h3>{presentation.title}</h3><p>{presentation.subtitle}</p>
            <button className="storyline__opening-action" onClick={beginStory}>{t('storyIntro.begin')}<span>↗</span></button>
            <small>{t('storyIntro.newScene')}</small>
          </div>
        </section>}
        {phase === 'prologue' && presentation && <section className="storyline__prologue" aria-label={t('storyIntro.prologue')}>
          {firstPhoto && <img src={firstPhoto} alt=""/>}<div className="storyline__prologue-shade"/>
          <div className="storyline__prologue-copy" key={introIndex}><span>{presentation.time}</span><i/><p>{prologue[introIndex]?.text}</p>
            <div className="storyline__dots" aria-label={`${introIndex + 1} / ${prologue.length}`}>{prologue.map((p, i) => <i key={p.no} className={i <= introIndex ? 'is-active' : ''}/>)}</div>
          </div>
          <footer><button className="storyline__opening-action" onClick={() => introIndex + 1 < prologue.length ? setIntroIndex(v => v + 1) : setPhase('story')}>
            {t(introIndex + 1 < prologue.length ? 'storyIntro.continue' : inner ? 'storyIntro.seeScene' : 'storyIntro.seeMessages')}<span>→</span></button>
            <button className="storyline__opening-skip" onClick={() => setPhase('story')}>{t(inner ? 'storyIntro.skipToScene' : 'storyIntro.skipToMessages')}</button>
          </footer>
        </section>}
        {phase === 'arrival' && arrival && <section className="storyline__arrival" aria-label={t('storyIntro.arrival')}>
          {lastPhoto && <img src={lastPhoto} alt=""/>}<div className="storyline__arrival-shade"/>
          <div><span>{arrival.label}</span><h3>{arrival.text}</h3><p>{t('storyIntro.together')}</p></div>
        </section>}
      </div>
      {(phase === 'story' || phase === 'arrival') && <footer className="storyline__cta-bar">
        {!finished && <p className="storyline__hint">{t('아래로 내려 이야기를 끝까지 읽어보세요')}</p>}
        <button type="button" className="storyline__cta" disabled={!stage.isPlayable || !finished} onClick={() => arrival && phase === 'story' ? setPhase('arrival') : startMeeting()}>
          {!arrival && <Icon name={stage.isPlayable ? 'videocam' : 'lock'} size={20} filled />}
          {stage.isPlayable && arrival ? (phase === 'arrival' ? arrival.action_text : t('storyIntro.meet')) : t(stage.isPlayable ? '통화하기' : stage.isCleared ? '클리어한 이야기예요' : '아직 잠긴 이야기예요')}
        </button>
        <button type="button" className="storyline__skip" disabled={!stage.isPlayable} onClick={startMeeting}>{t(arrival ? 'storyIntro.skip' : '건너뛰고 통화하기')}</button>
      </footer>}
    </dialog>, document.body,
  )
}

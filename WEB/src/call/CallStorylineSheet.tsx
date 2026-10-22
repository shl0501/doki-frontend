import { useCallback, useEffect, useId, useMemo, useRef, useState } from 'react'
import { createPortal } from 'react-dom'
import { Icon } from '../components/Icon'
import type { StageIntroPage, StageIntroPanel } from '../api/types'
import type { CallStage } from '../domain/callStage'
import { callStoryline } from '../domain/callStoryline'
import { StageIntroPanels } from './StageIntroPanels'
import { PhotoChatStory } from './PhotoChatStory'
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
  /** 그녀 프로필 사진 — photo_chat 의 알림·채팅 프로필 원형. */
  avatarUrl?: string | null
  stageVideo?: string | null
  onStart: () => void
  onBegin?: () => void
  onPause?: () => void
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
  const { stage, characterName, onClose, onStart, onPhaseChange, onBegin } = props
  const { t } = useLocale()
  const dialog = useRef<HTMLDialogElement>(null)
  const back = useRef<HTMLButtonElement>(null)
  const titleId = useId()
  const started = useRef(false)
  const warmed = useRef(false)
  const [finished, setFinished] = useState(false)
  const panels = useMemo<StageIntroPanel[]>(() => {
    if (props.introPanels?.length) return [...props.introPanels].sort((a, b) => a.no - b.no)
    let lines: string[]
    if (props.introPages?.length) lines = [...props.introPages].sort((a, b) => a.page - b.page).map(p => [p.title, p.body].filter(Boolean).join('\n'))
    else if (props.serverStory?.trim()) lines = props.serverStory.split('\n\n').filter(Boolean)
    else {
      const story = callStoryline(stage.index, characterName, t)
      lines = [story.logline, ...story.beats]
    }
    return lines.map((text, no) => ({ no, type: 'MONOLOGUE', text }))
  }, [props.introPanels, props.introPages, props.serverStory, stage.index, characterName, t])
  const presentation = panels.find(p => p.presentation)?.presentation
  const prologue = useMemo(() => (presentation?.prologue_panel_nos ?? []).flatMap(no => panels.filter(p => p.no === no && p.type === 'MONOLOGUE')), [presentation, panels])
  const feed = useMemo(() => panels.filter(p => !prologue.some(intro => intro.no === p.no)), [panels, prologue])
  const [phase, setPhase] = useState<StoryPhase>(() => presentation ? 'cover' : 'story')
  const [introIndex, setIntroIndex] = useState(0)
  const arrival = panels.find(p => p.type === 'ARRIVAL')
  const firstPhoto = panels.find(p => p.type === 'PHOTO')?.image ?? props.stagePhoto
  const lastPhoto = [...panels].reverse().find(p => p.type === 'PHOTO')?.image ?? props.stagePhoto
  const inner = !feed.some(p => p.type === 'MESSAGE')
  // 서버가 스테이지별로 켠다. 값이 없거나 모르는 값이면 아래 기존 화면 그대로.
  const photoChat = presentation?.layout === 'photo_chat'
  // 표지 영상(photo_chat 만). '동작 줄이기'면 포스터(첫 사진)만 보이고, 영상이 깨지면 사진으로 돌아간다.
  const [videoFailed, setVideoFailed] = useState(false)
  const [reducedMotion] = useState(() => window.matchMedia('(prefers-reduced-motion: reduce)').matches)
  const coverVideo = photoChat && !videoFailed && props.stageVideo ? props.stageVideo : null
  // onError 만으로는 React 가 듣기 전에 난 실패를 놓친다 — 붙는 순간 상태를 보고, 이후 실패는 직접 듣는다.
  const watchCoverVideo = useCallback((node: HTMLVideoElement | null) => {
    if (!node) return
    if (node.error) { setVideoFailed(true); return }
    node.addEventListener('error', () => setVideoFailed(true), { once: true })
  }, [])
  const startMeeting = () => {
    if (!stage.isPlayable || started.current) return
    started.current = true
    onStart()
  }
  const goBack = () => {
    // photo_chat 은 프롤로그부터 끝까지 한 번에 흐르는 연출이라, 뒤로 가면 표지로(다시 시작하면 처음부터).
    if (photoChat) {
      if (phase === 'cover') onClose()
      else { props.onPause?.(); warmed.current = false; setPhase('cover') }
      return
    }
    if (phase === 'arrival') setPhase('story')
    else if (phase === 'story' && presentation && prologue.length) { setIntroIndex(prologue.length - 1); setPhase('prologue') }
    else if (phase === 'prologue' && introIndex > 0) setIntroIndex(v => v - 1)
    else if (phase === 'prologue') { props.onPause?.(); warmed.current = false; setPhase('cover') }
    else onClose()
  }
  const warm = () => { if (!warmed.current) { warmed.current = true; onBegin?.() } }
  const beginStory = () => { warm(); setIntroIndex(0); setPhase(prologue.length ? 'prologue' : 'story') }
  useEffect(() => {
    if (!presentation && !warmed.current) {
      warmed.current = true
      onBegin?.()
    }
  }, [presentation, onBegin])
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
    <dialog ref={dialog} data-phase={phase} className={`storyline-dialog ${arrival && !photoChat ? 'storyline-dialog--meeting' : ''} ${photoChat ? 'storyline-dialog--photo-chat' : ''}`} aria-labelledby={titleId}
      onCancel={e => { e.preventDefault(); goBack() }}>
      <nav className="storyline__navigation" aria-label={t('call.story')} hidden={photoChat && phase !== 'cover'}>
        <button ref={back} type="button" aria-label={t('common.goBack')} onClick={goBack}><svg width="24" height="24" viewBox="0 0 24 24" fill="none" aria-hidden="true"><path d="M15 5l-7 7 7 7" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" /></svg></button>
        <h2 id={titleId}>{phase === 'prologue' ? presentation?.place : characterName}</h2><span aria-hidden="true" />
      </nav>
      <div className="storyline__reading">
        {!photoChat && <div className="storyline__feed" hidden={phase !== 'story'}>
          <StageIntroPanels panels={feed} characterName={characterName} isActive={phase === 'story'} onProgress={setFinished} />
        </div>}
        {photoChat && presentation && phase !== 'cover' && <PhotoChatStory prologue={prologue} feed={feed} presentation={presentation}
          characterName={characterName} avatar={props.avatarUrl} fallbackPhoto={lastPhoto} canStart={stage.isPlayable}
          blockedText={t(stage.isCleared ? 'stage.cleared' : 'call.storyline.locked')}
          onStart={startMeeting} onBack={goBack} onPhase={setPhase} />}
        {phase === 'cover' && presentation && <section className="storyline__cover" aria-label={t('storyIntro.cover')}>
          {coverVideo
            ? <video className="storyline__cover-video" src={coverVideo} poster={firstPhoto ?? undefined} autoPlay={!reducedMotion} muted loop playsInline
                preload={reducedMotion ? 'none' : 'auto'} aria-hidden="true" ref={watchCoverVideo}/>
            : firstPhoto && <img src={firstPhoto} alt=""/>}<div className="storyline__cover-shade"/>
          <div className="storyline__cover-top"><span className="storyline__brand">ping<span>.</span></span><span>{characterName} · {String(stage.index).padStart(2, '0')}</span></div>
          <div className="storyline__cover-copy"><span>{presentation.relationship}</span><h3>{presentation.title}</h3><p>{presentation.subtitle}</p>
            <button className="storyline__opening-action" onClick={beginStory}>{t('storyIntro.begin')}<span>{photoChat ? '→' : '↗'}</span></button>
            <small>{t('storyIntro.newScene')}</small>
          </div>
        </section>}
        {!photoChat && phase === 'prologue' && presentation && <section className="storyline__prologue" aria-label={t('storyIntro.prologue')}>
          {firstPhoto && <img src={firstPhoto} alt=""/>}<div className="storyline__prologue-shade"/>
          <div className="storyline__prologue-copy" key={introIndex}><span>{presentation.time}</span><i/><p>{prologue[introIndex]?.text}</p>
            <div className="storyline__dots" aria-label={`${introIndex + 1} / ${prologue.length}`}>{prologue.map((p, i) => <i key={p.no} className={i <= introIndex ? 'is-active' : ''}/>)}</div>
          </div>
          <footer><button className="storyline__opening-action" onClick={() => introIndex + 1 < prologue.length ? setIntroIndex(v => v + 1) : setPhase('story')}>
            {t(introIndex + 1 < prologue.length ? 'storyIntro.continue' : inner ? 'storyIntro.seeScene' : 'storyIntro.seeMessages')}<span>→</span></button>
            <button className="storyline__opening-skip" onClick={() => { warm(); setPhase('story') }}>{t(inner ? 'storyIntro.skipToScene' : 'storyIntro.skipToMessages')}</button>
          </footer>
        </section>}
        {!photoChat && phase === 'arrival' && arrival && <section className="storyline__arrival" aria-label={t('storyIntro.arrival')}>
          {lastPhoto && <img src={lastPhoto} alt=""/>}<div className="storyline__arrival-shade"/>
          <div><span>{arrival.label}</span><h3>{arrival.text}</h3><p>{t('storyIntro.together')}</p></div>
        </section>}
      </div>
      {!photoChat && (phase === 'story' || phase === 'arrival') && <footer className="storyline__cta-bar">
        {!finished && <p className="storyline__hint">{t('call.storyline.scrollHint')}</p>}
        <button type="button" className="storyline__cta" disabled={!stage.isPlayable || !finished} onClick={() => arrival && phase === 'story' ? setPhase('arrival') : startMeeting()}>
          {!arrival && <Icon name={stage.isPlayable ? 'videocam' : 'lock'} size={20} filled />}
          {stage.isPlayable && arrival ? (phase === 'arrival' ? arrival.action_text : t('storyIntro.meet')) : t(stage.isPlayable ? 'common.call' : stage.isCleared ? 'stage.cleared' : 'call.storyline.locked')}
        </button>
        <button type="button" className="storyline__skip" disabled={!stage.isPlayable} onClick={startMeeting}>{t(arrival ? 'storyIntro.skip' : 'call.storyline.skipToCall')}</button>
      </footer>}
    </dialog>, document.body,
  )
}

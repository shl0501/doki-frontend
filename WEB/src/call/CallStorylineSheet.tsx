import { useEffect, useId, useMemo, useRef, useState } from 'react'
import { createPortal } from 'react-dom'
import { Icon } from '../components/Icon'
import type { StageIntroPage, StageIntroPanel } from '../api/types'
import type { CallStage } from '../domain/callStage'
import { callStoryline } from '../domain/callStoryline'
import { StageIntroPanels } from './StageIntroPanels'
import { useLocale } from '../i18n/LocaleProvider'
import './CallStorylineSheet.css'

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
}

/** 같은 이야기 흐름을 모바일과 데스크톱에서 읽는다. 건너뛰기만 완료 조건을 우회한다. */
export function CallStorylineSheet(props: CallStorylineSheetProps) {
  const { open, stage, characterName, onClose, onStart } = props
  const { t } = useLocale()
  const visible = open && !!stage && (stage.isUnlocked || stage.isCleared)
  const dialog = useRef<HTMLDialogElement>(null)
  const back = useRef<HTMLButtonElement>(null)
  const titleId = useId()
  const [finishedKey, setFinishedKey] = useState<string | null>(null)
  const panels = useMemo<StageIntroPanel[]>(() => {
    if (props.introPanels?.length) return [...props.introPanels].sort((a, b) => a.no - b.no)
    let lines: string[]
    if (props.introPages?.length) {
      lines = [...props.introPages].sort((a, b) => a.page - b.page)
        .map((p) => [p.title, p.body].filter(Boolean).join('\n'))
    } else if (props.serverStory?.trim()) lines = props.serverStory.split('\n\n').filter(Boolean)
    else {
      const story = callStoryline(stage?.index ?? 1, characterName)
      lines = [story.logline, ...story.beats]
    }
    return lines.map((text, no) => ({ no, type: 'MONOLOGUE', text }))
  }, [props.introPanels, props.introPages, props.serverStory, stage?.index, characterName])
  const contentKey = JSON.stringify([characterName, stage?.index, panels])
  const finished = finishedKey === contentKey

  useEffect(() => {
    if (!visible) { setFinishedKey(null); return }
    const node = dialog.current
    if (!node) return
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
  }, [visible])

  if (!visible || !stage) return null
  const enabled = stage.isPlayable && finished
  return createPortal(
    <dialog ref={dialog} className="storyline-dialog" aria-labelledby={titleId}
      onCancel={(e) => { e.preventDefault(); onClose() }}>
      <nav className="storyline__navigation" aria-label={t('이야기')}>
        <button ref={back} type="button" aria-label={t('뒤로가기')} onClick={onClose}><Icon name="chevron_left" size={24} /></button>
        <h2 id={titleId}>{characterName}</h2><span aria-hidden="true" />
      </nav>
      <div className="storyline__reading">
        <StageIntroPanels key={contentKey} panels={panels}
          onProgress={(done) => { if (done) setFinishedKey(contentKey) }} />
      </div>
      <footer className="storyline__cta-bar">
        {!finished && <p className="storyline__hint">{t('아래로 내려 이야기를 끝까지 읽어보세요')}</p>}
        <button type="button" className="storyline__cta" disabled={!enabled} onClick={onStart}>
          <Icon name={stage.isPlayable ? 'videocam' : 'lock'} size={20} filled />
          {t(stage.isPlayable ? '통화하기' : stage.isCleared ? '클리어한 이야기예요' : '아직 잠긴 이야기예요')}
        </button>
        <button type="button" className="storyline__skip" disabled={!stage.isPlayable} onClick={onStart}>
          {t('건너뛰고 통화하기')}
        </button>
      </footer>
    </dialog>, document.body,
  )
}

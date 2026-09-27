import { useRef, useState } from 'react'
import { CallResultView, GirlfriendReveal } from '../../call/CallResultView'
import { CallReplySuggestions } from '../../call/CallReplySuggestions'
import { CallStorylineSheet } from '../../call/CallStorylineSheet'
import { StageTransitionEffect } from '../call/CallStagePickerPage'
import { SAMPLE_PANELS } from './stageIntroSamples'
import '../call/VideoCallPage.css'

/** Development-only visual harness. Never starts or settles a server call. */
export default function CallVisualPreviewPage() {
  const params = new URLSearchParams(window.location.search)
  const mode = params.get('mode') ?? 'relationship'
  const photo = SAMPLE_PANELS['seoyeon-1'].find(panel => panel.image)?.image ?? null
  const [done, setDone] = useState(false)
  const [input, setInput] = useState('')
  const field = useRef<HTMLTextAreaElement>(null)
  const close = () => setDone(true)
  if (done) return <p role="status">미리보기 완료</p>
  return <div style={{ position: 'fixed', inset: 0, background: '#0e0e14', color: '#fff' }}>
    {mode === 'relationship' ? <GirlfriendReveal characterName="이서연" profilePhotoUrl={photo} onClose={close} />
    : mode === 'story' || mode === 'locked-story' ? <CallStorylineSheet open stage={{ index: 1, name: '알아가는 중', isUnlocked: mode === 'story', isCleared: false, isPlayable: mode === 'story' }} characterName="이서연" introPanels={SAMPLE_PANELS['seoyeon-1']} onStart={close} onClose={close} />
    : mode === 'clear' || mode === 'unlock' ? <StageTransitionEffect kind={mode} stage={mode === 'clear' ? 1 : 2} />
    : mode === 'replies' || mode === 'loading' ? <div className="videocall"><div className="videocall__workspace" /><div className="videocall__dock"><CallReplySuggestions loading={mode === 'loading'} items={mode === 'loading' ? [] : [
      { id: '1', text: '어떤 포인트에서 마음이 사로잡히셨는지 작가님의 의도와 겹쳐 보여서 흥미롭네요.' },
      { id: '2', text: '이 작품 앞에 서 계신 서연 씨 모습이 그 어떤 액자 속 풍경보다 더 작품 같아 보여요.' },
      { id: '3', text: '작품 속에 숨겨진 마법사 라면 레시피라도 찾으신 것처럼 눈이 반짝이시네요.' },
    ]} onPick={text => { setInput(text); field.current?.focus() }} /><div className="videocall__input-row"><textarea ref={field} aria-label="통화 메시지" className="videocall__input" value={input} onChange={event => setInput(event.target.value)} /></div></div></div>
    : <CallResultView outcome={mode === 'fail' ? 'fail' : 'success'} videoUrl={null} characterName="이서연" profilePhotoUrl={photo} stage={mode === 'final' ? 3 : 1} onRetry={close} onNextStage={close} onProfile={close} onClose={close} />}
  </div>
}

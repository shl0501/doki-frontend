import { useRef, useState, type CSSProperties } from 'react'
import { CallResultView, GirlfriendReveal } from '../../call/CallResultView'
import { AffinityMeter } from '../../call/AffinityMeter'
import { CallReplySuggestions } from '../../call/CallReplySuggestions'
import { CallStorylineSheet } from '../../call/CallStorylineSheet'
import { StageTransitionEffect } from '../call/CallStagePickerPage'
import { SAMPLE_PANELS } from './stageIntroSamples'
import { useLocale } from '../../i18n/LocaleProvider'
import '../call/VideoCallPage.css'

/** Development-only visual harness. Never starts or settles a server call. */
export default function CallVisualPreviewPage() {
  const { t } = useLocale()
  const params = new URLSearchParams(window.location.search)
  const mode = params.get('mode') ?? 'relationship'
  const photo = SAMPLE_PANELS['seoyeon-1'].find(panel => panel.image)?.image ?? null
  const [done, setDone] = useState(false)
  const [input, setInput] = useState('')
  const field = useRef<HTMLTextAreaElement>(null)
  const close = () => setDone(true)
  if (mode === 'layout') return <CallLayoutPreview />
  if (done) return <p role="status">미리보기 완료</p>
  return <div style={{ position: 'fixed', inset: 0, background: '#0e0e14', color: '#fff' }}>
    {mode === 'relationship' ? <GirlfriendReveal characterName="이서연" profilePhotoUrl={photo} onClose={close} />
    : mode === 'story' || mode === 'locked-story' ? <CallStorylineSheet open stage={{ index: 1, name: '알아가는 중', isUnlocked: mode === 'story', isCleared: false, isPlayable: mode === 'story' }} characterName="이서연" introPanels={SAMPLE_PANELS['seoyeon-1']} onStart={close} onClose={close} />
    : mode === 'clear' || mode === 'unlock' ? <StageTransitionEffect kind={mode} stage={mode === 'clear' ? 1 : 2} />
    : mode === 'replies' || mode === 'loading' ? <div className="videocall"><div className="videocall__workspace" /><div className="videocall__dock"><CallReplySuggestions loading={mode === 'loading'} items={mode === 'loading' ? [] : [
      { id: '1', text: '어떤 포인트에서 마음이 사로잡히셨는지 작가님의 의도와 겹쳐 보여서 흥미롭네요.' },
      { id: '2', text: '이 작품 앞에 서 계신 서연 씨 모습이 그 어떤 액자 속 풍경보다 더 작품 같아 보여요.' },
      { id: '3', text: '작품 속에 숨겨진 마법사 라면 레시피라도 찾으신 것처럼 눈이 반짝이시네요.' },
    ]} onPick={text => { setInput(text); field.current?.focus() }} /><div className="videocall__input-row"><textarea ref={field} aria-label={t('call.inputAria')} className="videocall__input" value={input} onChange={event => setInput(event.target.value)} /></div></div></div>
    : <CallResultView outcome={mode === 'fail' ? 'fail' : 'success'} videoUrl={null} characterName="이서연" profilePhotoUrl={photo} stage={mode === 'final' ? 3 : 1} onRetry={close} onNextStage={close} onProfile={close} onClose={close} />}
  </div>
}


/** Exercises the production layout without opening a paid/RTC session. */
function CallLayoutPreview() {
  const { t } = useLocale()
  const [feedback, setFeedback] = useState('none')
  const [replies, setReplies] = useState('none')
  const [transcript, setTranscript] = useState(false)
  const [connected, setConnected] = useState(false)
  const [keyboard, setKeyboard] = useState(false)
  const [affinityScore, setAffinityScore] = useState<number | null>(null)
  const affinity = affinityScore === null ? null : { score: affinityScore, target: 50, rulesVersion: 'affinity-rules-v2', lastTurn: { turnNo: 3, turnTotal: affinityScore === 25 ? -5 : 8, topCategory: null } }
  const [input, setInput] = useState('')
  const field = useRef<HTMLTextAreaElement>(null)
  const longText = '길게 인식된 문장도 영상의 크기를 바꾸지 않고 안내 안에서 읽을 수 있어야 합니다. '.repeat(20)
  return <div style={{ position: 'fixed', inset: 0 }}>
    <div className="videocall" style={{ '--call-visible-height': keyboard ? '55dvh' : undefined } as CSSProperties}>
      <header className="videocall__header">
        <button className="videocall__back" aria-label={t('common.back')}>←</button>
        <div className="videocall__identity"><h1>이하은</h1><div className="videocall__connection">{connected ? '연결됨 · 영상통화' : '연결 중…'}</div>{connected && <div className="videocall__mic-status">마이크 켜짐</div>}</div>
        <div className="videocall__mission"><span>친해지기</span><strong>9 / 10 <small>턴</small></strong><AffinityMeter affinity={affinity} usedTurns={3} /></div>
        <button className="videocall__end">{t('callCredit.endCall')}</button>
      </header>
      <div className="videocall__workspace">
        <div className="videocall__stage"><AffinityMeter affinity={affinity} usedTurns={3} /><div style={{ position: 'absolute', inset: 0, background: 'radial-gradient(ellipse at 50% 40%, #40303c, #08090b)' }} />
          <div className="videocall__subtitles"><div className="videocall__bubble"><span className="videocall__bubble-who">이하은</span><span className="videocall__bubble-text">마이크 안내와 추천 답장이 떠도 영상 무대의 크기는 그대로 유지돼요.</span></div></div>
        </div>
        {transcript && <aside className="videocall__transcript"><div className="videocall__transcript-head"><h2>{t('call.transcript')}</h2><button aria-label="대화 닫기" onClick={() => setTranscript(false)}>×</button></div><div className="videocall__transcript-list">{Array.from({ length: 20 }, (_, i) => <div key={i} className="videocall__transcript-row"><strong>이하은</strong><span>{longText.slice(0, 100)}</span></div>)}</div></aside>}
      </div>
      <footer className="videocall__dock">
        <div className="videocall__feedback">
          {(feedback === 'listening' || feedback === 'long') && <div className="videocall__dictation is-listening" aria-live="polite"><div><strong>듣는 중</strong></div><p>{feedback === 'long' ? longText : '말씀하세요'}</p></div>}
          {feedback === 'error' && <div className="videocall__error" role="alert"><span>{longText.slice(0, 250)}</span><button onClick={() => setFeedback('none')}>{t('common.confirm')}</button></div>}
          {feedback === 'mic' && <p className="videocall__mic-note">마이크를 사용할 수 없어요. 입력창으로 메시지를 보내주세요.</p>}
        </div>
        <div className="videocall__toolbar"><div className="videocall__tools"><button className="videocall__tool" onClick={() => setTranscript(value => !value)}>{t('call.chat')}</button></div><button className="videocall__confess">{t('call.confess')}</button></div>
        <div className="videocall__reply-slot"><CallReplySuggestions loading={replies === 'loading'} items={replies === 'ready' ? [{ id: '1', text: longText.slice(0, 150) }, { id: '2', text: '오늘은 어떤 하루를 보내셨어요?' }, { id: '3', text: '하은 씨 이야기를 조금 더 듣고 싶어요.' }] : []} onPick={text => { setInput(text); field.current?.focus() }} /></div>
        <div className="videocall__input-row"><textarea ref={field} className="videocall__input" aria-label={t('call.inputAria')} value={input} onChange={event => setInput(event.target.value)} /><button className="videocall__send" aria-label={t('call.send')}>↑</button></div>
        <p className="videocall__input-hint">Enter로 보내기 · Shift+Enter 줄바꿈</p>
      </footer>
    </div>
    <details style={{ position: 'fixed', top: 115, left: 12, zIndex: 100, maxWidth: 'calc(100% - 24px)', background: '#181820', color: '#fff', padding: 8 }}><summary>검증 상태</summary><div style={{ display: 'flex', flexWrap: 'wrap', gap: 6 }}>
      {['none', 'listening', 'long', 'error', 'mic'].map(value => <button key={value} onClick={() => setFeedback(value)}>{'안내 ' + value}</button>)}
      {['none', 'loading', 'ready'].map(value => <button key={value} onClick={() => setReplies(value)}>{'추천 ' + value}</button>)}
      <button onClick={() => setConnected(value => !value)}>연결 전환</button>
      <button onClick={() => setKeyboard(value => !value)}>키보드 영역 전환</button>
      <button onClick={() => setAffinityScore(30)}>호감도 증가</button>
      <button onClick={() => setAffinityScore(25)}>호감도 감소</button>
    </div></details>
  </div>
}

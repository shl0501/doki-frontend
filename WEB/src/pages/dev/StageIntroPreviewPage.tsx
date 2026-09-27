import { useState } from 'react'
import { CallActionSheet } from '../../call/CallActionSheet'
import { CallStorylineSheet } from '../../call/CallStorylineSheet'
import { SAMPLE_CHARACTERS, SAMPLE_META, SAMPLE_PANELS } from './stageIntroSamples'
import './StageIntroPreviewPage.css'

/** 실제 컴포넌트를 사용하는 읽기 전용 개발 미리보기. */
export default function StageIntroPreviewPage() {
  const [charId, setCharId] = useState<string>(SAMPLE_CHARACTERS[0][0])
  const [stageNo, setStageNo] = useState(1)
  const [open, setOpen] = useState(false)
  const [locked, setLocked] = useState(false)
  const [actionsOpen, setActionsOpen] = useState(false)
  const [status, setStatus] = useState('')
  const key = `${charId}-${stageNo}`
  const name = SAMPLE_CHARACTERS.find(([id]) => id === charId)![1]
  return <div className="sip-preview" data-theme="dark">
    <header className="sip-preview__bar"><strong>통화 전 이야기 · 실제 화면 미리보기</strong><span>통화 요청 없이 읽기·건너뛰기·잠금 상태를 확인합니다.</span></header>
    <div className="sip-preview__tabs">{SAMPLE_CHARACTERS.map(([id, label]) => <button key={id} className={id === charId ? 'is-on' : ''} onClick={() => { setCharId(id); setStageNo(1) }}>{label}</button>)}</div>
    <div className="sip-preview__tabs">{[1, 2, 3].map((n) => <button key={n} className={n === stageNo ? 'is-on' : ''} onClick={() => setStageNo(n)}>이야기 {n}</button>)}</div>
    <label><input type="checkbox" checked={locked} onChange={(e) => setLocked(e.target.checked)} /> 잠긴 스테이지 확인</label>
    <button className="sip-preview__cta" style={{ maxWidth: 320 }} onClick={() => { setStatus(locked ? '잠긴 스테이지는 이야기 미노출' : ''); setOpen(!locked) }}>이야기 열기</button>
    <button onClick={() => setActionsOpen(true)}>특별행동 섹터 유지 확인</button>
    <CallActionSheet open={actionsOpen} actions={[
      { id: 1, label: '애교 테스트', icon: null, description: '미리보기 전용', url: '', category: 'aegyo' },
      { id: 2, label: '터치 테스트', icon: null, description: '미리보기 전용', url: '', category: 'touch' },
    ]} onClose={() => setActionsOpen(false)} onPick={() => { setActionsOpen(false); setStatus('행동 선택 완료 · 다시 열어 섹터 유지 확인') }} />
    <p role="status">{status}</p>
    <CallStorylineSheet open={open} characterName={name}
      stage={{ index: stageNo, name: '검증용 단계', isUnlocked: !locked, isCleared: false, isPlayable: !locked }}
      introPanels={SAMPLE_PANELS[key] ?? []} onClose={() => { setOpen(false); setStatus('뒤로가기 완료') }}
      onStart={() => { setOpen(false); setStatus(`통화 진입 조건 통과 · 실제 통화는 시작하지 않음. 첫 대사: ${SAMPLE_META[key]?.callOpen ?? ''}`) }} />
  </div>
}

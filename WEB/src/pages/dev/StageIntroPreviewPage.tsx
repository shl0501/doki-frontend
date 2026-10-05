import { useState } from 'react'
import { CallActionSheet } from '../../call/CallActionSheet'
import { CallStorylineSheet } from '../../call/CallStorylineSheet'
import { profileFacts, profileTmiItems } from '../../domain/profileCard'
import { ProfileFlipCard } from '../profile/ProfileFlipCard'
import { PROFILE_CARD_SAMPLES } from './profileCardSamples'
import { SAMPLE_CHARACTERS, SAMPLE_META, SAMPLE_PANELS, SAMPLE_PHOTO_CHAT_PANELS } from './stageIntroSamples'
import './StageIntroPreviewPage.css'

/** 무대 영상 — dev 서버 /characters/{id} 의 stage_preview_urls 에서 옮겨 적었다(미리보기 전용). */
const SAMPLE_STAGE_VIDEOS: Record<string, string> = {
  'seoyeon-1': 'https://cdn.dev.dokilabs.com/api-svc/characters/2/profile/7401a1ac914848cf93ad19be231067cc/original.mp4',
  'seoyeon-2': 'https://cdn.dev.dokilabs.com/api-svc/characters/2/profile/9fb8d1576b6e4ec1875ecf90794c564e/original.mp4',
  'seoyeon-3': 'https://cdn.dev.dokilabs.com/api-svc/characters/2/profile/bad9b48f0a464dde8e078a71a062a20b/original.mp4',
  'haeun-2': 'https://cdn.dev.dokilabs.com/api-svc/characters/5/profile/6c3ba98eb6cb450cb6e659b286c7d0d5/original.mp4',
  'haeun-3': 'https://cdn.dev.dokilabs.com/api-svc/characters/5/profile/8a5cef5bed654545a821c4f7543d6af1/original.mp4',
}

const FLOW = [['cover', '표지'], ['prologue-1', '도입 1'], ['prologue-2', '도입 2'], ['story', '대화 · 선택 · 사진 3장'], ['arrival', '장소 도착'], ['meeting', '첫 인사']] as const
/** Production story components, followed by an explicitly simulated first greeting. */
export default function StageIntroPreviewPage() {
  const query = new URLSearchParams(window.location.search)
  const requestedCharacter = query.get('character')
  const requestedStage = Number(query.get('stage'))
  const [charId, setCharId] = useState<string>(() => SAMPLE_CHARACTERS.find(([id]) => id === requestedCharacter)?.[0] ?? SAMPLE_CHARACTERS[0][0])
  const [stageNo, setStageNo] = useState(() => [1,2,3].includes(requestedStage) ? requestedStage : 1)
  const [open, setOpen] = useState(() => query.get('open') === '1')
  const [locked, setLocked] = useState(false)
  // photo_chat 레이아웃(서연 2·하은 2·세라 2). ?layout=photo_chat 으로 켠 채 열 수 있다.
  const [photoChat, setPhotoChat] = useState(() => query.get('layout') === 'photo_chat')
  const [actionsOpen, setActionsOpen] = useState(false)
  const [status, setStatus] = useState('')
  const [phase, setPhase] = useState<string>('cover')
  const [meeting, setMeeting] = useState(false)
  const [nextLine, setNextLine] = useState(false)
  // 프로필 카드 미리보기. 관계 단계를 바꿔 TMI 잠금이 풀리는 모습을 본다(서버가 하는 일을 흉내 낸다).
  const [cardOpen, setCardOpen] = useState(false)
  const [cardStage, setCardStage] = useState(0)
  const key = `${charId}-${stageNo}`
  const name = SAMPLE_CHARACTERS.find(([id]) => id === charId)![1]
  const photoChatPanels = SAMPLE_PHOTO_CHAT_PANELS[key]
  const panels = (photoChat && photoChatPanels) || SAMPLE_PANELS[key] || []
  const meta = SAMPLE_META[key]
  const presentation = panels[0]?.presentation
  const meetingPhoto = [...panels].reverse().find(p => p.type === 'PHOTO')
  const coverPhoto = panels.find(p => p.type === 'PHOTO')?.image
  const card = PROFILE_CARD_SAMPLES[charId]
  const cardView = card && { ...card, tmi_items: card.tmi_items.map(item => cardStage < (item.reveal_stage ?? 0) ? { reveal_stage: item.reveal_stage, locked: true } : item) }
  const startPreview = () => {
    setStatus(locked ? '잠긴 스테이지는 이야기 미노출' : '')
    setPhase('cover'); setNextLine(false); setMeeting(false); setOpen(!locked)
  }
  return <div className="sip-preview" data-theme="dark">
    <header className="sip-preview__bar"><strong>스테이지 보기 · 전체 플로우</strong><span>승인 시안의 표지부터 첫 인사까지. 첫 인사는 연출 미리보기이며 실제 통화를 요청하지 않습니다.</span></header>
    <div className="sip-preview__tabs">{SAMPLE_CHARACTERS.map(([id, label]) => <button key={id} className={id === charId ? 'is-on' : ''} onClick={() => { setCharId(id); setStageNo(1); setPhase('cover') }}>{label}</button>)}</div>
    <div className="sip-preview__tabs">{[1, 2, 3].map(n => <button key={n} className={n === stageNo ? 'is-on' : ''} onClick={() => { setStageNo(n); setPhase('cover') }}>이야기 {n}</button>)}</div>
    <ol className="sip-preview__flow" aria-label="스테이지 전체 순서">{FLOW.map(([id, label]) => <li key={id} className={phase === id || (phase === 'prologue' && id.startsWith('prologue')) ? 'is-current' : ''}>{label}</li>)}</ol>
    <article className="sip-preview__stage-card">
      {coverPhoto && <img src={coverPhoto} alt=""/>}
      <div><span>{name} · {String(stageNo).padStart(2,'0')}</span><h1>{presentation?.title ?? meta?.title}</h1><p>{presentation?.relationship}</p></div>
    </article>
    <label><input type="checkbox" checked={locked} onChange={e => setLocked(e.target.checked)} /> 잠긴 스테이지 확인</label>
    <label><input type="checkbox" checked={photoChat} onChange={e => setPhotoChat(e.target.checked)} /> 사진 채팅(photo_chat) 화면 — {photoChatPanels ? '이 스테이지에 샘플 있음' : '샘플은 서연 2 · 하은 2 · 세라 2'}</label>
    <button className="sip-preview__cta" style={{ maxWidth: 360 }} onClick={startPreview}>스테이지 보기</button>
    <a className="sip-preview__gallery" href="http://127.0.0.1:5187/full-flow/index.html" target="_blank" rel="noreferrer">15개 스테이지 · 전체 화면 순서로 보기 ↗</a>
    {cardView && <>
      <div className="sip-preview__tabs" aria-label="프로필 카드에서 볼 관계 단계">{[0, 1, 2, 3].map(n => <button key={n} className={n === cardStage ? 'is-on' : ''} onClick={() => setCardStage(n)}>{n === 0 ? '처음' : n === 3 ? '여자친구' : `${n}단계 완료`}</button>)}</div>
      <button className="sip-preview__cta" style={{ maxWidth: 360 }} onClick={() => setCardOpen(true)}>프로필 카드 보기</button>
    </>}
    <button onClick={() => setActionsOpen(true)}>특별행동 섹터 유지 확인</button>
    <CallActionSheet open={actionsOpen} actions={[
      { id: 1, label: '애교 테스트', icon: null, description: '미리보기 전용', url: '', category: 'aegyo' },
      { id: 2, label: '터치 테스트', icon: null, description: '미리보기 전용', url: '', category: 'touch' },
    ]} onClose={() => setActionsOpen(false)} onPick={() => { setActionsOpen(false); setStatus('행동 선택 완료 · 다시 열어 섹터 유지 확인') }} />
    <p role="status">{status}</p>
    <CallStorylineSheet open={open} characterName={name}
      stage={{ index: stageNo, name: meta?.title ?? '이야기', isUnlocked: !locked, isCleared: false, isPlayable: !locked }}
      introPanels={panels} avatarUrl={meetingPhoto?.image} stageVideo={SAMPLE_STAGE_VIDEOS[key] ?? null} onPhaseChange={setPhase}
      onClose={() => { setOpen(false); setStatus('뒤로가기 완료') }}
      onStart={() => { setOpen(false); setMeeting(true); setPhase('meeting'); setStatus('통화 진입 조건 통과 · 실제 통화는 시작하지 않음') }} />
    {cardOpen && cardView && <ProfileFlipCard name={cardView.name} subtitle={cardView.subtitle} description={cardView.description}
      photoUrl={coverPhoto ?? null} facts={profileFacts(cardView)} tmiItems={profileTmiItems(cardView)} initialFace="intro" onClose={() => setCardOpen(false)} />}
    {meeting && <div className="sip-preview__meeting" role="dialog" aria-modal="true" aria-label="첫 인사 연출 미리보기" data-phase="meeting">
      {meetingPhoto?.image && <img className="sip-preview__meeting-photo" src={meetingPhoto.image} alt={meetingPhoto.text ?? ''}/>}<div className="sip-preview__meeting-shade"/>
      <header><button aria-label="표지부터 다시 보기" onClick={startPreview}>←</button><span>{name} · 첫 인사 연출 미리보기</span><button aria-label="미리보기 닫기" onClick={() => setMeeting(false)}>×</button></header>
      <div className="sip-preview__greeting"><span>{panels.find(p => p.type === 'ARRIVAL')?.label}</span><h2>{name}</h2><blockquote>{meta?.callOpen}</blockquote>{nextLine && <p>{meta?.nextLine}</p>}
        <button onClick={() => setNextLine(true)} disabled={nextLine}>{nextLine ? '첫 대화까지 확인했어요' : '이어지는 첫 대화 보기'}</button>
        <button onClick={startPreview}>표지부터 다시 보기</button>
        {stageNo < 3 && <button onClick={() => { setMeeting(false); setStageNo(v => v + 1); setPhase('cover') }}>다음 스테이지 선택</button>}
      </div>
    </div>}
  </div>
}

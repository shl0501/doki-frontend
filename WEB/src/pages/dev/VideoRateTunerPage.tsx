import { useEffect, useMemo, useRef, useState } from 'react'
import { ApiError, apiFetch } from '../../api/client'
import { callApi } from '../../api/callApi'
import type { CallAction, CallClips } from '../../api/types'
import { CALL_VIDEO_RATE } from '../../config/constants'
import {
  CALL_VIDEO_RATE_KEY,
  CALL_VIDEO_RATE_MAX,
  CALL_VIDEO_RATE_MIN,
  callVideoRateKey,
  parseCallVideoRates,
  type CallVideoRates,
} from '../../domain/remoteConfigValues'

interface CharacterRow { id: number; name: string }

const TOKEN_KEY = 'dokilabs.dev.adminToken'
const readToken = () => { try { return window.sessionStorage.getItem(TOKEN_KEY) ?? '' } catch { return '' } }
const keepToken = (value: string) => { try { window.sessionStorage.setItem(TOKEN_KEY, value) } catch { /* 이번 화면에서만 */ } }

/**
 * 통화 영상 배속 조절 — 캐릭터마다 통화 영상(대기·반응·후속)을 틀어 놓고 배속을 맞춘 뒤 저장한다.
 *
 * 저장은 원격 설정 `call.video_rate`(api-svc `app_config`, 공개 키)에 한다 — 웹·iOS·Android 가 앱 배포 없이
 * 같은 값을 쓴다. 관리자 API(`PUT /api/v1/admin/content/config/{key}`)라 `X-Admin-Token` 이 필요하다.
 * 토큰은 이 탭(sessionStorage)에만 둔다. dev 서버 프록시(/api)로 가므로 CORS 에 걸리지 않는다.
 */
export default function VideoRateTunerPage() {
  const [characters, setCharacters] = useState<CharacterRow[]>([])
  const [charId, setCharId] = useState<number | null>(null)
  const [stage, setStage] = useState(1)
  const [clips, setClips] = useState<CallClips | null>(null)
  const [actions, setActions] = useState<CallAction[]>([])
  const [blocked, setBlocked] = useState(false)
  const [saved, setSaved] = useState<CallVideoRates>({ default: null, characters: {} })
  const [rate, setRate] = useState(CALL_VIDEO_RATE)
  const [token, setToken] = useState(readToken)
  const [status, setStatus] = useState('')
  const videos = useRef<HTMLVideoElement[]>([])

  const loadSaved = async () => {
    const config = await apiFetch<Record<string, string>>('/api/v1/app/config', { auth: 'none' })
    const rates = parseCallVideoRates(config?.[CALL_VIDEO_RATE_KEY])
    setSaved(rates)
    return rates
  }

  useEffect(() => {
    void (async () => {
      const rows: CharacterRow[] = []
      let cursor: string | null = null
      do {
        const page: { characters: CharacterRow[]; next_cursor: string | null } = await apiFetch('/api/v1/characters', {
          auth: 'optional', query: { limit: 50, cursor },
        })
        rows.push(...page.characters)
        cursor = page.next_cursor
      } while (cursor)
      setCharacters(rows)
      setCharId(rows[0]?.id ?? null)
      await loadSaved()
    })().catch(e => setStatus(`불러오기 실패: ${String(e)}`))
  }, [])

  // 단계 값 → 캐릭터 값 → default → 웹 내장값(앱과 같은 순서)
  const savedRate = (id: number) =>
    saved.characters[callVideoRateKey(id, stage)] ?? saved.characters[String(id)] ?? saved.default ?? CALL_VIDEO_RATE
  const stageKey = charId === null ? '' : callVideoRateKey(charId, stage)

  useEffect(() => {
    if (charId === null) return
    setRate(savedRate(charId))
    setClips(null)
    setActions([])
    setBlocked(false)
    const controller = new AbortController()
    // 성인 등급(박세라·한소민 등)은 로그인 + 본인인증한 계정에만 영상을 준다.
    const adultGate = (e: unknown) => e instanceof ApiError && (e.code === 'IDENTITY_VERIFICATION_REQUIRED' || e.status === 401)
    callApi.clips(charId, stage, controller.signal).then(setClips).catch(e => {
      if (controller.signal.aborted) return
      if (adultGate(e)) setBlocked(true)
      else setStatus(`${charId}번 영상 목록 실패: ${String(e)}`)
    })
    callApi.actions(charId, stage, controller.signal).then(setActions).catch(() => { /* 행동이 없거나 막힌 캐릭터 */ })
    return () => controller.abort()
    // saved 가 바뀌어도(저장 직후) 슬라이더는 그대로 둔다. 단계를 바꾸면 그 단계의 저장값으로 맞춘다.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [charId, stage])

  // 재생 중인 영상 전부에 배속을 바로 건다.
  useEffect(() => { for (const video of videos.current) if (video) video.playbackRate = rate }, [rate, clips])

  // 말하기 영상은 뺀다(입 모양을 목소리에 맞춰 1배로 트는 영상이라 배속과 상관없다). 나머지는 전부, 같은 영상은 한 번만.
  const samples = useMemo(() => {
    if (!clips) return []
    const seen = new Set<string>()
    const once = (items: { label: string; url: string }[]) => items.filter(item => item.url && !seen.has(item.url) && seen.add(item.url))
    const idle = once(Object.entries(clips.idle).flatMap(([mood, list]) => list.map(c => ({ label: `대기 · ${mood}`, url: c.url }))))
    const pick = (label: string, list: CallClips['reaction']) => once(list.map(c => ({ label: `${label} · ${c.title ?? c.clip_key}`, url: c.url })))
    const special = once(actions.filter(a => a.url).slice(0, 6).map(a => ({ label: `특별 행동 · ${a.label}`, url: a.url })))
    return [...idle, ...pick('반응', clips.reaction), ...pick('후속', clips.followup), ...special]
  }, [clips, actions])

  const save = async (next: number | null) => {
    if (charId === null) return
    if (!token.trim()) { setStatus('관리자 토큰을 넣어 주세요'); return }
    keepToken(token.trim())
    setStatus('저장 중…')
    try {
      // 다른 캐릭터 값을 덮지 않게, 서버의 지금 값을 다시 읽고 이 캐릭터만 바꾼다.
      const current = await loadSaved()
      // 이 캐릭터의 이 단계에만 저장한다(`id:단계`). 단계마다 의상·장소가 달라 템포도 다르다.
      const characters = { ...current.characters }
      const key = callVideoRateKey(charId, stage)
      if (next === null) delete characters[key]
      else characters[key] = Math.round(next * 100) / 100
      const value = JSON.stringify({ ...(current.default !== null ? { default: current.default } : {}), characters })
      await apiFetch(`/api/v1/admin/content/config/${CALL_VIDEO_RATE_KEY}`, {
        method: 'PUT', auth: 'none', headers: { 'X-Admin-Token': token.trim() },
        body: { value, is_public: true, description: '캐릭터별 통화 영상 배속 {"default":n,"characters":{"id":n}} — /dev/video-rate 에서 조절' },
      })
      const after = await loadSaved()
      setStatus(next === null
        ? `저장됨 — ${charId}번 ${stage}단계는 기본값으로 돌아갔어요`
        : `저장됨 — ${charId}번 ${stage}단계 ${after.characters[callVideoRateKey(charId, stage)]}배 (앱은 다음 실행 때 받아요)`)
    } catch (e) {
      setStatus(`저장 실패: ${String(e)}`)
    }
  }

  const dirty = charId !== null && Math.abs(rate - savedRate(charId)) > 0.001
  const name = characters.find(c => c.id === charId)?.name ?? ''

  return <div style={{ minHeight: '100vh', background: '#0c0d10', color: '#eee', padding: 16, fontFamily: 'system-ui' }}>
    <h2 style={{ margin: '0 0 4px' }}>통화 영상 배속 조절</h2>
    <p style={{ margin: '0 0 12px', color: '#999', fontSize: 13 }}>
      캐릭터를 고르고 영상을 보면서 배속을 맞춘 뒤 저장하세요. 웹·iOS·Android 가 같은 값을 씁니다(앱 배포 없음).
      값이 없는 캐릭터는 각 앱의 기본 배속(웹 {CALL_VIDEO_RATE}배)입니다.
    </p>

    <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, marginBottom: 10 }}>
      {characters.map(c => {
        const own = [1, 2, 3].map(n => saved.characters[callVideoRateKey(c.id, n)]).map((v, i) => v === undefined ? null : `${i + 1}단계 ${v}`).filter(Boolean).join(' ')
          || (saved.characters[String(c.id)] !== undefined ? `${saved.characters[String(c.id)]}` : '')
        return <button key={c.id} onClick={() => setCharId(c.id)} style={{
          padding: '6px 10px', borderRadius: 16, border: '1px solid #444', cursor: 'pointer',
          background: c.id === charId ? '#e6e6e6' : '#1b1d22', color: c.id === charId ? '#111' : '#ddd',
        }}>{c.name}{own ? ` · ${own}×` : ''}</button>
      })}
    </div>

    <div style={{ display: 'flex', gap: 6, marginBottom: 12 }}>
      {[1, 2, 3].map(n => <button key={n} onClick={() => setStage(n)} style={{
        padding: '4px 10px', borderRadius: 12, border: '1px solid #444', cursor: 'pointer',
        background: n === stage ? '#444' : 'transparent', color: '#ddd',
      }}>{n}단계 영상</button>)}
    </div>

    {charId !== null && <div style={{ position: 'sticky', top: 0, zIndex: 2, background: '#0c0d10', padding: '8px 0 12px', borderBottom: '1px solid #222' }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 12, flexWrap: 'wrap' }}>
        <b>{name} · {stage}단계</b>
        <input type="range" min={CALL_VIDEO_RATE_MIN} max={CALL_VIDEO_RATE_MAX} step={0.05} value={rate}
          onChange={e => setRate(Number(e.target.value))} style={{ width: 260 }} />
        <b style={{ fontSize: 22, minWidth: 64 }}>{rate.toFixed(2)}×</b>
        {[1, 1.1, 1.2, 1.25, 1.3, 1.4, 1.5].map(v => <button key={v} onClick={() => setRate(v)}
          style={{ padding: '2px 8px', borderRadius: 10, border: '1px solid #444', background: 'transparent', color: '#bbb', cursor: 'pointer' }}>{v}</button>)}
      </div>
      <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginTop: 10, flexWrap: 'wrap' }}>
        <span style={{ color: '#999', fontSize: 13 }}>{stage}단계 저장된 값: {saved.characters[stageKey] !== undefined ? `${saved.characters[stageKey]}×` : `없음(지금 ${savedRate(charId)}×)`}</span>
        <input type="password" placeholder="관리자 토큰 (X-Admin-Token)" value={token} onChange={e => setToken(e.target.value)}
          style={{ padding: '6px 8px', borderRadius: 6, border: '1px solid #444', background: '#16181c', color: '#eee', width: 220 }} />
        <button onClick={() => void save(rate)} disabled={!dirty}
          style={{ padding: '6px 14px', borderRadius: 8, border: 0, background: dirty ? '#4f8cff' : '#333', color: '#fff', cursor: dirty ? 'pointer' : 'default' }}>저장</button>
        <button onClick={() => void save(null)} disabled={saved.characters[stageKey] === undefined}
          style={{ padding: '6px 10px', borderRadius: 8, border: '1px solid #555', background: 'transparent', color: '#ccc', cursor: 'pointer' }}>기본값으로</button>
      </div>
      {status && <p role="status" style={{ margin: '8px 0 0', fontSize: 13, color: '#9fc1ff' }}>{status}</p>}
    </div>}

    {blocked && <p role="alert" style={{ color: '#f0b' }}>
      이 캐릭터는 성인 등급이라 <b>로그인 + 본인인증</b>한 계정으로만 영상을 볼 수 있어요. <a href="/login" style={{ color: '#9fc1ff' }}>로그인하러 가기</a> 후 이 주소로 다시 오세요.
    </p>}
    {charId !== null && !clips && !blocked && <p>영상 불러오는 중…</p>}
    {clips && clips.stage !== stage && <p style={{ color: '#d9a' }}>{stage}단계 세트가 없어 {clips.stage}단계 영상을 보여 줍니다.</p>}
    <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(200px, 1fr))', gap: 10, marginTop: 12 }}>
      {samples.map((s, i) => <figure key={`${charId}-${stage}-${s.url}`} style={{ margin: 0 }}>
        <video ref={el => { if (el) { videos.current[i] = el; el.playbackRate = rate } }} src={s.url}
          autoPlay loop muted playsInline style={{ width: '100%', aspectRatio: '9 / 16', objectFit: 'cover', borderRadius: 8, background: '#000' }} />
        <figcaption style={{ fontSize: 12, color: '#aaa', marginTop: 4 }}>{s.label}</figcaption>
      </figure>)}
    </div>
    {clips && samples.length === 0 && <p>이 단계에는 통화 영상이 없어요.</p>}
  </div>
}

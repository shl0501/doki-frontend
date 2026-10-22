import { useCallback, useEffect, useRef, useState } from 'react'
import { callApi } from '../api/callApi'
import { conversationApi } from '../api/conversationApi'
import { StreamError } from '../api/conversationStreamApi'
import { TEXT_CHAT_DISABLED_MESSAGE, webLimitOf } from '../domain/webDailyLimit'
import { creditShortageOf } from '../domain/callCredit'
import { runConversationTurn } from '../api/conversationTurnStream'
import {
  GATEWAY_BUSY_POLL_MS,
  GATEWAY_BUSY_REMAINING_S,
  SPEECH_GAP_TOLERANCE_MS,
  SPEECH_TICK_MS,
} from '../config/constants'
import type { TurnVoice } from '../domain/callTurnVoice'
import type { ConversationTurnEffect, StreamAffinity, StreamAssessmentReady } from '../domain/conversationTurnState'
import { DialogueGeneration, DialogueTurnHistory, sentencesIn } from '../domain/dialogueSentenceBuffer'
import { DialogueSubtitleTurn } from '../domain/dialogueSubtitleTurn'
import { useReplySuggestions } from '../hooks/useReplySuggestions'
import { remoteConfig } from '../stores/remoteConfigStore'
import { callMediaCache } from './media/callMediaCache'
import { ensureAudioContext } from './rtc/audioContext'
import type { RtcVoiceSession } from './rtc/rtcVoiceSession'
import type { SpeechActivity } from './rtc/speechActivity'
import { earlyPickText } from './earlyPickText'
import { StreamTextPacer } from './streamTextPacer'

/**
 * 통화 한 턴의 상태머신. iOS `VideoCallView` 의 `sendMessage`/`streamTurn`/`applyCallTurnEffect`/
 * `startLipTracking`/`loadGreetingIfNeeded`/`stopSpeech` 이식.
 *
 * ## 턴 시퀀스
 * ```
 * send()  → stopSpeech()(끼어들기) → invalidateOpening → 내 메시지 추가
 *         → runConversationTurn(messages:stream)  [POST ×4 + events 재수신, 검증은 도메인]
 *             accepted     → voice.setMuted(false)   (끼어들며 껐던 소리를 되살린다)
 *             appendDraft  → 페이서(글자 단위)에 넣는다 → 문장 경계마다 버블 하나(ID 추적)
 *             clearDraft   → 이번 턴 임시 버블만 걷는다
 *             commit       → finishInput → followup 선택 → drain → 정본 재분할 → ID 정합
 *                            → speechDispatchDone → onReplyLanded
 *         → 404/CHAT_STREAM_NOT_AVAILABLE 이면 기존 POST 로 폴백. 부분 수신 뒤 오류면 재전송 금지.
 * ```
 *
 * ## 자막은 여러 버블
 * 문장 경계(`DialogueSentenceBuffer`)마다 버블을 하나씩 붙이고, 흐르는 꼬리는 `provisionalSubtitle`
 * (가상 id -2)로 보인다. 정본과 다르면 **추적 중인 ID만** 갈아 끼운다 — 사진 버블 같은 다른
 * 메시지가 중간에 끼어도 엉뚱한 것을 지우지 않는다.
 *
 * ## 음성은 서버가 접수한다 (iOS 패리티)
 * `tts_client_id` 를 받은 서버 사슬(api → chat-svc → voice-svc)이 문장 생성과 동시에 접수하고
 * 소리는 WebRTC 로 흘러 들어온다. output_ready 시점이면 접수는 끝나 있다(speechDispatchDone).
 *
 * ## 스피커는 음소거만 (웹 추가)
 * 끄더라도 서버 사슬은 그대로 돈다 — `tts_client_id` 는 회선이 붙었으면 항상 싣고, 비스트리밍
 * 턴도 mp3 를 그대로 받는다. 그래야 꺼진 동안의 대사도 원장에 남아 **다시 듣기가 된다**.
 * 바뀌는 것은 **로컬 재생뿐**이다 — 회선은 Gain 0(`setSpeakerEnabled`), 파일은 `element.muted`.
 *
 * ## 턴 키
 * 자막 턴 하나에 키 하나(`turnKey`). 버블에 찍어 두고 `voiceTurns[key]` 에 그 턴의 소리 출처를
 * 적어 두면, 다시 듣기가 "이 대사의 소리"를 턴 단위로 찾는다.
 *
 * ## 클립 타이밍
 *  - emotion: 고른 즉시 튼다(배속). 말과 겹쳐도 화면은 살아 있다.
 *  - speaking: 대기 영상과 같은 속도로 틀고, **무음 0.8초 + 이 턴의 문장을 다 보낸 뒤**에 끊는다.
 *    문장 사이 틈에 끊겼다가 다시 말하면 되살린다.
 *  - 남은 발화 판단은 200ms 마다 게이트웨이 `GET /api/sessions` busy/queue_len.
 */

export interface CallMessage {
  id: number
  fromMe: boolean
  text: string
  /** 이 말이 속한 대화 턴. 다시 듣기가 턴 단위라 버블마다 찍어 둔다(흐르는 꼬리는 -1). */
  turnKey: number
  kind?: "call" | "divider"
}

export interface OverlayClip {
  /** 재생용 URL(로컬 캐시 또는 원격). */
  url: string
  playing: boolean
  rate: number
  kind: 'speaking' | 'emotion' | 'action'
  /** 끝난 뒤 idle 을 이 무드로 잇는다. */
  mood: string | null
}

interface Options {
  characterId: number
  stage: number | null
  voice: RtcVoiceSession
  speech: SpeechActivity
  /**
   * 스피커가 켜져 있는가. **음소거 깃발일 뿐이다** — 서버에 보내는 것은 달라지지 않고,
   * 회선 밖 파일 재생(`speak`)을 `muted` 로 틀지 정하는 데만 쓴다(회선 Gain 은 세션이 맡는다).
   */
  speakerEnabled: boolean
  /** 무드가 바뀌면 그 무드의 대기 영상을 미리 받아 두게 한다. */
  onMoodChange: (mood: string) => void
  /** 한 턴의 답변이 자막까지 다 흐른 뒤. 턴 소진 판정(finishIfTurnsExhausted)이 여기 물린다. */
  onReplyLanded?: () => void
  /** 미션 통화만 평가 칩을 기다린다. 자유 통화에는 공략도 계약이 없다. */
  awaitAffinity?: boolean
  /** 답변 확정 후 평가 결과를 통화 원장에서 읽는다. 평가 지연은 다음 턴을 막지 않는다. */
  loadAffinity?: (signal: AbortSignal) => Promise<StreamAffinity | null>
  /**
   * 첫 마디를 청했더니 서버가 "이 run 은 이미 대화가 오갔다"(409 OPENING_ALREADY_PLAYED)고 했다.
   * 화면은 0턴인데 대화 엔진은 지난 판을 잇고 있다는 뜻이라, 부른 쪽이 서버 전사로 화면을 맞춘다.
   */
  onOpeningAlreadyPlayed?: () => void
  /**
   * 오늘 나눌 수 있는 대화를 다 썼다(웹, 429 DAILY_REPLY_LIMIT_REACHED). 다시 보내도 같은 답이라
   * 오류 줄을 띄우지 않고 부른 쪽이 통화를 접는다.
   */
  onDailyReplyLimit?: () => void
  /**
   * 크레딧이 모자라 턴·첫 마디를 받지 않았다(402 INSUFFICIENT_CREDIT, 여자친구 통화의 분 단위 과금).
   * 오류 줄을 띄우지 않고 부른 쪽이 "크레딧 소진" 막을 띄운다. 접수되지 않은 내 말은 화면에서 걷고
   * 그 글을 넘긴다(첫 마디면 null) — 충전 뒤 다시 보낼 수 있게.
   */
  onInsufficientCredit?: (rejectedText: string | null) => void
  /**
   * 서버가 감정 클립을 못 골랐을 때(none·실패·타임아웃) 대신 틀 한 편. 한 턴에 최소 한 편은 움직이게
   * 한다 — `domain/fallbackClip`. 직전에 대신 튼 키를 넘기면 그것은 피한다.
   */
  pickFallbackClip?: (avoidKey: string | null) => { clip_key: string; url: string; mood: string | null } | null
}

/** 흐르는 꼬리 버블의 가상 id (iOS -2). */
export const PROVISIONAL_SUBTITLE_ID = -2

export function useCallTurn({
  characterId,
  stage,
  voice,
  speech,
  speakerEnabled,
  onMoodChange,
  onReplyLanded,
  awaitAffinity = false,
  loadAffinity,
  onOpeningAlreadyPlayed,
  onDailyReplyLimit,
  onInsufficientCredit,
  pickFallbackClip: pickFallback,
}: Options) {
  const [messages, setMessages] = useState<CallMessage[]>([])
  const [provisionalSubtitle, setProvisionalSubtitle] = useState<string | null>(null)
  const [isSending, setIsSending] = useState(false)
  /**
   * 첫 마디(turn 0) 스트림이 열려 있는 동안 참. 이 동안은 입력을 받지 않는다 — 첫 마디 도중에
   * 보내면 오프닝 스트림을 끊게 되고, 서버가 그 run 을 한동안 잠근 채로 두는 경우가 있다.
   */
  const [isOpening, setIsOpening] = useState(false)
  /** 이번 턴 자막이 아직 흐르는 중인가(정본 정합 전). 고백·정산은 이게 내려간 뒤에만. */
  const [subtitlePresenting, setSubtitlePresenting] = useState(false)
  /** 키(모듈 문구) 또는 서버 `Error.message` — 화면은 `displayText` 로 키만 번역한다. */
  const [errorMessage, setErrorMessage] = useState<string | null>(null)
  const [overlay, setOverlay] = useState<OverlayClip | null>(null)
  const [actionLoading, setActionLoading] = useState(false)
  /** 현재 대화 턴(사용자 발화 + 이어지는 캐릭터 문장)의 메시지 ID. 렌더용 사본. */
  const [turnMessageIds, setTurnMessageIds] = useState<number[]>([])
  /** 턴 키별 소리 출처. 다시 듣기 버튼이 이것만 본다. */
  const [voiceTurns, setVoiceTurns] = useState<Record<number, TurnVoice>>({})
  const [affinity, setAffinity] = useState<StreamAssessmentReady['affinity'] | null>(null)
  const affinityPoll = useRef<AbortController | null>(null)

  /**
   * 확정 응답 뒤의 추천 답변 — 다른 메시지 상태와 마찬가지로 **턴 키**에 묶는다.
   * 자막이 다 흐르거나 음성이 끝나기를 기다리지 않는다(러너가 확정을 돌려주는 즉시 청한다).
   */
  const { state: suggestionState, items: suggestionItems, begin: beginReplySuggestions, hide: hideReplySuggestions } =
    useReplySuggestions(String(characterId))

  const messagesRef = useRef<CallMessage[]>([])
  const nextId = useRef(1)
  /** 지금 턴의 번호. 늦게 도착한 지난 턴의 콜백은 이걸 보고 버린다. */
  const turnSeq = useRef(0)
  /**
   * 지금 대화 턴의 키. `turnSeq` 와 달리 **자막 턴 하나에 하나**이고(스트리밍 도중에도 안 오른다),
   * 버블·소리 출처를 같은 값으로 묶는다.
   */
  const turnKey = useRef(0)
  const voiceTurnsRef = useRef<Record<number, TurnVoice>>({})
  /** 행동 영상을 이미 고르러 보낸 턴. 첫 문장에서 한 번 보내면 대사가 끝나도 다시 보내지 않는다. */
  const pickedFor = useRef<number | null>(null)
  /** 이번 턴에 흘러온 초안. 첫 문장이 차면 고르러 보낸다(`earlyPickText`). */
  const draftText = useRef('')
  const lastUserMessage = useRef('')
  const streamedThisTurn = useRef(false)
  const speechDispatchDone = useRef(false)
  const subtitlePresentingRef = useRef(false)
  const activePacer = useRef<StreamTextPacer | null>(null)
  const subtitleTurn = useRef(new DialogueSubtitleTurn())
  const replyHistory = useRef(new DialogueTurnHistory())
  const openingGeneration = useRef(new DialogueGeneration())
  const openingAbort = useRef<AbortController | null>(null)
  const audio = useRef<HTMLAudioElement | null>(null)
  const abort = useRef<AbortController | null>(null)
  /** speaking 클립을 되살리기 위해 기억해 둔 URL·무드. */
  const armedSpeaking = useRef<{ url: string; mood: string | null } | null>(null)
  const overlayRef = useRef<OverlayClip | null>(null)
  /** 원격 오버레이를 스트리밍하는 동안 배경 캐시가 회선을 나눠 먹지 않게 세운다. */
  const overlayOwnsBandwidth = useRef(false)
  const releaseOverlayBandwidth = useCallback(() => {
    if (!overlayOwnsBandwidth.current) return
    overlayOwnsBandwidth.current = false
    callMediaCache.resumeDraining()
  }, [])
  const prepareOverlayUrl = useCallback((remoteUrl: string) => {
    releaseOverlayBandwidth()
    if (!callMediaCache.isCached(remoteUrl)) {
      callMediaCache.pauseDraining()
      overlayOwnsBandwidth.current = true
    }
    return callMediaCache.playbackUrl(remoteUrl)
  }, [releaseOverlayBandwidth])
  useEffect(() => {
    overlayRef.current = overlay
  }, [overlay])

  const onReplyLandedRef = useRef(onReplyLanded)
  useEffect(() => {
    onReplyLandedRef.current = onReplyLanded
  }, [onReplyLanded])
  const onOpeningAlreadyPlayedRef = useRef(onOpeningAlreadyPlayed)
  useEffect(() => {
    onOpeningAlreadyPlayedRef.current = onOpeningAlreadyPlayed
  }, [onOpeningAlreadyPlayed])
  const onDailyReplyLimitRef = useRef(onDailyReplyLimit)
  useEffect(() => {
    onDailyReplyLimitRef.current = onDailyReplyLimit
  }, [onDailyReplyLimit])
  const onInsufficientCreditRef = useRef(onInsufficientCredit)
  useEffect(() => {
    onInsufficientCreditRef.current = onInsufficientCredit
  }, [onInsufficientCredit])
  const pickFallbackRef = useRef(pickFallback)
  useEffect(() => {
    pickFallbackRef.current = pickFallback
  }, [pickFallback])
  const lastFallbackKey = useRef<string | null>(null)
  const onMoodChangeRef = useRef(onMoodChange)
  useEffect(() => {
    onMoodChangeRef.current = onMoodChange
  }, [onMoodChange])

  const speakerRef = useRef(speakerEnabled)
  useEffect(() => {
    speakerRef.current = speakerEnabled
    // 재생을 끊지 않는다 — 음소거만. 재생 중이던 파일도 그 자리에서 소리만 꺼졌다 켜진다.
    if (audio.current) audio.current.muted = !speakerEnabled
  }, [speakerEnabled])

  /**
   * 이번 턴의 소리를 회선으로 받을 것인가. 스피커와 무관하다 — 꺼져 있어도 서버 사슬은
   * 그대로 돌려 원장에 남긴다(다시 듣기). 안 들리게 하는 것은 회선 Gain 몫.
   */
  const voiceChannel = useCallback(() => (voice.isConnected ? voice.clientId : null), [voice])

  const usedTurns = messages.filter((message) => message.fromMe).length

  /* ---------------------------- 메시지 ---------------------------- */

  const commitMessages = useCallback((next: CallMessage[]) => {
    messagesRef.current = next
    setMessages(next)
    setTurnMessageIds(replyHistory.current.messageIDs)
  }, [])

  const appendMessage = useCallback(
    (fromMe: boolean, text: string): number => {
      const id = nextId.current++
      replyHistory.current.record(id)
      commitMessages([...messagesRef.current, { id, fromMe, text, turnKey: turnKey.current }])
      return id
    },
    [commitMessages],
  )

  const removeMessages = useCallback(
    (ids: number[]) => {
      if (ids.length === 0) return
      const set = new Set(ids)
      replyHistory.current.remove(ids)
      commitMessages(messagesRef.current.filter((message) => !set.has(message.id)))
    },
    [commitMessages],
  )

  const setPresenting = useCallback((value: boolean) => {
    subtitlePresentingRef.current = value
    setSubtitlePresenting(value)
  }, [])

  /** 새 사용자 발화·오프닝·결말이 시작되면 펼치기 범위를 새 대화 턴으로 바꾼다. */
  const beginSubtitleTurn = useCallback(() => {
    replyHistory.current.beginTurn()
    turnKey.current += 1
    setTurnMessageIds([])
  }, [])

  /**
   * 이 턴의 소리 출처를 적어 둔다. 늦게 도착한 지난 턴의 콜백이 지금 턴을 덮지 않게
   * **턴 시작 때 잡아 둔 키**로만 부른다.
   */
  const recordTurnVoice = useCallback((key: number, patch: Partial<TurnVoice>) => {
    const before = voiceTurnsRef.current[key] ?? { turnId: null, voiced: false, fileUrl: null, landed: false }
    const next = { ...voiceTurnsRef.current, [key]: { ...before, ...patch } }
    voiceTurnsRef.current = next
    setVoiceTurns(next)
  }, [])

  /** 스트리밍 글자를 현재 문장 말풍선에 붙인다. 문장부호 뒤 공백이 도착하면 앞 문장을 확정한다. */
  const revealSubtitle = useCallback(
    (letter: string) => {
      for (const sentence of subtitleTurn.current.append(letter)) {
        const id = appendMessage(false, sentence)
        subtitleTurn.current.recordDisplayed(id, sentence)
      }
      const current = subtitleTurn.current.current
      setProvisionalSubtitle(current.length === 0 ? null : current)
    },
    [appendMessage],
  )

  /** 정본 자막(비스트리밍 응답·결말 대사)도 같은 속도로 흘려보낸다. */
  const presentCanonicalSubtitle = useCallback(
    async (text: string, turn: number): Promise<boolean> => {
      activePacer.current?.reset()
      activePacer.current = null
      removeMessages(subtitleTurn.current.cancel())
      setProvisionalSubtitle(null)

      const pacer = new StreamTextPacer((letter) => {
        if (turn !== turnSeq.current) return
        revealSubtitle(letter)
      })
      activePacer.current = pacer
      pacer.append(text)
      pacer.finishInput()
      await pacer.drain()

      if (turn !== turnSeq.current || pacer !== activePacer.current) return false
      activePacer.current = null
      for (const sentence of subtitleTurn.current.finish()) {
        const id = appendMessage(false, sentence)
        subtitleTurn.current.recordDisplayed(id, sentence)
      }
      setProvisionalSubtitle(null)
      subtitleTurn.current.complete()
      setPresenting(false)
      return true
    },
    [appendMessage, removeMessages, revealSubtitle, setPresenting],
  )

  // 통화 영상 배속(캐릭터·단계별 원격 설정). 타이머·콜백이 다시 만들어지지 않게 ref 로 지금 값을 읽는다.
  const rateTarget = useRef({ characterId, stage })
  useEffect(() => { rateTarget.current = { characterId, stage } }, [characterId, stage])

  /* ----------------------- speaking 클립 컷 틱 ----------------------- */

  /**
   * iOS `startLipTracking`. **침묵이 0.8초 이어지고, 이 턴의 문장을 다 보낸 뒤에만** 말하기
   * 영상을 끊는다. 틈 사이에 다시 말하면 되살린다. 200ms 마다 게이트웨이에 남은 발화를 묻는다.
   */
  useEffect(() => {
    let silentSince: number | null = null
    let ticks = 0
    let polling = false
    const id = window.setInterval(() => {
      const now = speech.isSpeaking
      if (now) silentSince = null
      else if (silentSince === null) silentSince = performance.now()
      const settled = silentSince !== null && performance.now() - silentSince >= SPEECH_GAP_TOLERANCE_MS

      const current = overlayRef.current
      // 틈 사이에 끊겼다가 다시 말하기 시작했다. 영상도 되살린다.
      if (now && current === null && armedSpeaking.current) {
        const armed = armedSpeaking.current
        setOverlay({ url: armed.url, playing: true, rate: remoteConfig.callVideoRate(rateTarget.current.characterId, rateTarget.current.stage), kind: 'speaking', mood: armed.mood })
      }

      if (!now && settled && speechDispatchDone.current && current?.kind === 'speaking' && current.playing) {
        releaseOverlayBandwidth()
        setOverlay(null)
        armedSpeaking.current = null
        if (current.mood) onMoodChangeRef.current(current.mood)
      }

      // iOS startLipTracking: 첫 프레임 준비 콜백이 오지 못한 감정 영상은 TTS가 끝난
      // 시점에 한 번 더 시작한다. 준비된 영상은 handleOverlayReady에서 이미 시작한다.
      if (!now && settled && speechDispatchDone.current && current?.kind === 'emotion' && !current.playing) {
        setOverlay({ ...current, playing: true })
      }

      ticks += 1
      if (ticks % Math.max(1, Math.round(GATEWAY_BUSY_POLL_MS / SPEECH_TICK_MS)) === 0 && !polling) {
        polling = true
        void voice.isBusy().then((busy) => {
          polling = false
          if (busy === null) return
          speech.noteRemaining(busy ? GATEWAY_BUSY_REMAINING_S : 0)
        })
      }
    }, SPEECH_TICK_MS)
    return () => window.clearInterval(id)
  }, [releaseOverlayBandwidth, speech, voice])

  const handleOverlayEnded = useCallback(() => {
    const current = overlayRef.current
    releaseOverlayBandwidth()
    setOverlay(null)
    if (current?.kind === 'speaking') armedSpeaking.current = null
    if (current?.mood) onMoodChangeRef.current(current.mood)
  }, [releaseOverlayBandwidth])

  /** 재생은 선택 즉시 시작한다. 이 콜백은 구버전 상태와의 호환용이다. */
  const handleOverlayReady = useCallback(() => {
    setOverlay((current) => {
      if (!current || current.playing || current.kind !== 'emotion') return current
      return { ...current, playing: true }
    })
  }, [])

  /* ---------------------------- 행동 클립 ---------------------------- */

  /**
   * 행동 시트에서 고른 클립. 채팅·TTS 없이 영상만 튼다.
   * 선택 즉시 플레이어에 URL을 넘긴다. 캐시가 없으면 배경 다운로드만 잠시 세워 스트리밍에 몰아 준다.
   */
  const playActionClip = useCallback((remoteUrl: string) => {
    setActionLoading(false)
    setOverlay({ url: prepareOverlayUrl(remoteUrl), playing: true, rate: remoteConfig.callVideoRate(rateTarget.current.characterId, rateTarget.current.stage), kind: 'action', mood: null })
  }, [prepareOverlayUrl])

  /* ------------------------------ 음성 ------------------------------ */

  /**
   * 회선 밖에서 파일로 소리를 낸다 — 회선이 없을 때 비스트리밍 턴이 주는 mp3 폴백.
   * (저작 첫 마디의 파일 재생은 2026-09-17 에 없앴다 — 첫 마디도 회선으로 온다.)
   * 스피커가 꺼져 있어도 **틀기는 튼다** — `muted` 로만 재생한다. 재생을 건너뛰면 립싱크
   * 타이밍(`expectSoon`)까지 달라져 화면이 다르게 움직인다.
   */
  const speak = useCallback(
    (url: string | null) => {
      audio.current?.pause()
      audio.current = null
      if (!url || url.length === 0) return
      const element = new Audio(url)
      element.muted = !speakerRef.current
      audio.current = element
      void element.play().catch(() => {})
      // 잴 소리가 그래프에 없다. 자막이 뜨는 동안 입을 열어 둔다.
      speech.expectSoon()
    },
    [speech],
  )

  /**
   * 하던 말을 끊는다(iOS stopSpeech). 사용자가 끼어들었을 때.
   * 받는 쪽 트랙을 끄고, 보내는 쪽(게이트웨이)의 재생·대기열도 버린다. 화면도 그 자리에서 말이 끝난 것으로.
   */
  const stopSpeech = useCallback(() => {
    audio.current?.pause()
    audio.current = null
    voice.setMuted(true)
    void voice.flush()
    speech.noteRemaining(0)
    speechDispatchDone.current = true
    const current = overlayRef.current
    if (current?.kind === 'speaking') setOverlay(null)
    armedSpeaking.current = null
    pickedFor.current = null
  }, [speech, voice])

  /* ---------------------------- 클립 선택 ---------------------------- */

  const pickFollowupClip = useCallback(
    (replyText: string, mine: number) => {
      if (replyText.length === 0 || pickedFor.current === mine) return
      pickedFor.current = mine
      void (async () => {
        const startedAt = performance.now()
        const pick = await callApi.pickFollowupClip(characterId, replyText, {
          userMessage: lastUserMessage.current,
          stage,
        })
        if (import.meta.env.DEV) {
          console.info('[call:video-pick]', {
            elapsedMs: Math.round(performance.now() - startedAt),
            kind: pick?.kind ?? null,
            mood: pick?.mood ?? null,
            clipKey: pick?.clip?.clip_key ?? null,
            hasClip: Boolean(pick?.clip),
            currentTurn: mine === turnSeq.current,
          })
        }
        if (mine !== turnSeq.current) return
        // 이 엔드포인트는 감정 영상만 쓴다. 구버전 서버가 speaking 을 돌려주거나, 고른 게 없거나
        // (none·반복 금지에 다 걸림), 추론이 실패하면 예전에는 대기 영상만 돌았다 — 이번 턴에
        // 아무 반응도 없는 셈이다. 한 턴에 최소 한 편은 틀도록 세트에서 무난한 것을 대신 고른다.
        let chosen: { url: string; mood: string | null } | null = null
        if (pick?.clip && pick.kind === 'emotion') {
          chosen = { url: pick.clip.url, mood: pick.mood }
        } else {
          // 행동 시트에서 직접 튼 영상이 도는 중이면 대신 틀 것까지 얹지 않는다.
          if (overlayRef.current?.kind === 'action') return
          const fallback = pickFallbackRef.current?.(lastFallbackKey.current) ?? null
          if (fallback) {
            lastFallbackKey.current = fallback.clip_key
            chosen = { url: fallback.url, mood: fallback.mood }
          }
          if (import.meta.env.DEV) console.info('[call:video-pick]', { fallback: fallback?.clip_key ?? null })
        }
        if (!chosen) return
        const remote = chosen.url
        // 선택 결과를 받은 그 프레임에 새 플레이어를 시작한다. 같은 파일을 fetch와 video가
        // 중복 요청하지 않고, 원격 스트리밍 중에는 배경 캐시만 잠시 멈춘다.
        const playable = prepareOverlayUrl(remote)
        armedSpeaking.current = null
        setOverlay({ url: playable, playing: true, rate: remoteConfig.callVideoRate(rateTarget.current.characterId, rateTarget.current.stage), kind: 'emotion', mood: chosen.mood })
      })()
    },
    [characterId, prepareOverlayUrl, stage],
  )

  /* ---------------------------- 턴 효과 ---------------------------- */

  const applyTurnEffect = useCallback(
    (effect: ConversationTurnEffect) => {
      switch (effect.type) {
        case 'accepted':
          // 끼어들며 껐던 소리를 되살린다. 새 음성은 이 뒤에 오므로 옛 소리가 새어 나올 일이 없다.
          voice.setMuted(false)
          return
        case 'appendDraft': {
          if (!streamedThisTurn.current) {
            streamedThisTurn.current = true
            turnSeq.current += 1
          }
          setPresenting(true)
          if (activePacer.current === null) {
            const mine = turnSeq.current
            activePacer.current = new StreamTextPacer((letter) => {
              if (mine !== turnSeq.current) return
              revealSubtitle(letter)
            })
          }
          // `complete` 는 쓰지 않는다 — 큐도 같은 글자를 **이어붙이는** 방식이라 앞부분이 두 번 그려진다.
          activePacer.current.append(effect.delta)
          // 첫 문장이 차면 그때 고르러 보낸다 — 대사가 다 오기를 기다리면 그만큼 영상이 늦다.
          draftText.current += effect.delta
          if (pickedFor.current !== turnSeq.current) {
            const head = earlyPickText(draftText.current)
            if (head) pickFollowupClip(head, turnSeq.current)
          }
          // 발화는 서버가 이 초안을 만들면서 이미 접수하고 있다. 입만 미리 연다.
          if (voice.isConnected) speech.expectSoon()
          return
        }
        case 'clearDraft':
          // 초안을 버렸다(안전 가드·재시도). 버린 글로 고른 것은 정본이 오면 다시 고른다.
          draftText.current = ''
          if (pickedFor.current === turnSeq.current) pickedFor.current = null
          activePacer.current?.reset()
          activePacer.current = null
          removeMessages(subtitleTurn.current.cancel())
          setProvisionalSubtitle(null)
          setPresenting(false)
          return
        case 'commit': {
          const key = turnKey.current
          const whole = effect.segments
            .map((segment) => segment.trim())
            .filter((segment) => segment.length > 0)
            .join(' ')
          const pacer = activePacer.current
          if (!streamedThisTurn.current || pacer === null) {
            if (whole.length === 0) {
              subtitleTurn.current.complete()
              setProvisionalSubtitle(null)
              setPresenting(false)
              return // streamTurn 이 EMPTY_STREAM 으로 판단해 기존 API 로 폴백한다.
            }
            // 초안이 한 글자도 안 나온 결과(재접속 등)도 같은 페이서에 넣는다.
            if (!streamedThisTurn.current) {
              turnSeq.current += 1
              streamedThisTurn.current = true
            }
            const turn = turnSeq.current
            setPresenting(true)
            pickFollowupClip(whole, turn)
            if (voice.isConnected) speech.expectSoon()
            void presentCanonicalSubtitle(whole, turn).then((ok) => {
              if (!ok) return
              speechDispatchDone.current = true
              recordTurnVoice(key, { landed: true })
              onReplyLandedRef.current?.()
            })
            return
          }

          // **흐르던 자막을 여기서 끊지 않는다.** 남은 글자를 다 흘려보낸 뒤에 정본과 맞춘다.
          pacer.finishInput()
          // 첫 문장에서 아직 못 보냈으면(한 문장짜리 대사 등) 지금 보낸다 — 자막을 다 흘리기 전에.
          pickFollowupClip(whole, turnSeq.current)
          const turn = turnSeq.current
          void pacer.drain().then(() => {
            if (turn !== turnSeq.current || pacer !== activePacer.current) return
            activePacer.current = null
            for (const sentence of subtitleTurn.current.finish()) {
              const id = appendMessage(false, sentence)
              subtitleTurn.current.recordDisplayed(id, sentence)
            }
            setProvisionalSubtitle(null)
            // 안전 가드나 재시도가 초안을 고쳤다면 서버 정본으로 이번 문장들만 맞춘다.
            const reconciliation = subtitleTurn.current.reconciliation(sentencesIn(whole))
            removeMessages(reconciliation.removeIDs)
            for (const sentence of reconciliation.appendTexts) appendMessage(false, sentence)
            subtitleTurn.current.complete()
            setPresenting(false)
            speechDispatchDone.current = true
            recordTurnVoice(key, { landed: true })
            onReplyLandedRef.current?.()
          })
          return
        }
        case 'affinity':
          setAffinity(effect.assessment.affinity)
          return
        default:
          return
      }
    },
    [
      appendMessage,
      pickFollowupClip,
      presentCanonicalSubtitle,
      recordTurnVoice,
      removeMessages,
      revealSubtitle,
      setPresenting,
      speech,
      voice,
    ],
  )

  /** 이번 턴의 자막 상태를 비운다(새 턴 시작 시). */
  const resetTurnSubtitle = useCallback(() => {
    streamedThisTurn.current = false
    draftText.current = ''
    speechDispatchDone.current = false
    setProvisionalSubtitle(null)
    activePacer.current?.reset()
    activePacer.current = null
    removeMessages(subtitleTurn.current.cancel())
    setPresenting(false)
  }, [removeMessages, setPresenting])

  /* --------------------------- 스트리밍 턴 --------------------------- */

  const streamTurn = useCallback(
    async (message: string, signal: AbortSignal) => {
      resetTurnSubtitle()
      const key = turnKey.current
      const ttsClientId = voiceChannel()
      const sentTts = ttsClientId !== null
      if (import.meta.env.DEV) {
        console.info('[call:tts-request]', {
          kind: 'message',
          requested: sentTts,
          voiceConnected: sentTts,
        })
      }
      const { turnId } = await runConversationTurn(
        {
          kind: 'message',
          characterRef: String(characterId),
          message,
          clientMessageId: crypto.randomUUID(),
          ttsClientId,
          signal,
        },
        applyTurnEffect,
        // output_ready가 대화 턴의 완료다. 평가 워커가 늦거나 실패해도 입력을 풀어야 한다.
        { awaitAssessment: false },
      )
      if (import.meta.env.DEV) console.info('[call:tts-request]', { kind: 'message', accepted: true, turnId })
      // 소리를 회선으로 보냈다면 그 턴의 조각이 원장에 남는다 — 다시 듣기의 열쇠.
      recordTurnVoice(key, { turnId, voiced: sentTts })
      if (!streamedThisTurn.current) throw new StreamError(200, 'EMPTY_STREAM')
      if (awaitAffinity && loadAffinity && !signal.aborted && key === turnKey.current) {
        affinityPoll.current?.abort()
        const controller = new AbortController()
        affinityPoll.current = controller
        const expectedTurn = messagesRef.current.filter((row) => row.fromMe).length
        void (async () => {
          for (const delay of [1000, 2000, 4000, 8000, 12000, 12000]) {
            await new Promise<void>((resolve) => setTimeout(resolve, delay))
            if (controller.signal.aborted) return
            try {
              const latest = await loadAffinity(controller.signal)
              if (controller.signal.aborted || !latest?.lastTurn) continue
              setAffinity((current) =>
                (current?.lastTurn?.turnNo ?? -1) > latest.lastTurn!.turnNo ? current : latest,
              )
              if (latest.lastTurn.turnNo >= expectedTurn) return
            } catch {
              if (controller.signal.aborted) return
              // 일시적인 스냅샷 오류는 다음 폴링에서 복구한다.
            }
          }
        })()
      }
      if (!signal.aborted && key === turnKey.current) beginReplySuggestions(turnId)
    },
    [
      applyTurnEffect,
      awaitAffinity,
      loadAffinity,
      beginReplySuggestions,
      characterId,
      recordTurnVoice,
      resetTurnSubtitle,
      voiceChannel,
    ],
  )

  /* --------------------------- 비스트리밍 턴 -------------------------- */

  /** 기존 방식 — iOS `applyPlayback`. 답변이 다 만들어질 때까지 기다렸다가 한 번에 받는다. */
  const legacyTurn = useCallback(
    async (message: string, signal: AbortSignal) => {
      const key = turnKey.current
      const sentTts = voiceChannel() !== null
      const response = await conversationApi.send(characterId, message, {
        stage,
        ttsClientId: voiceChannel(),
        signal,
      })
      turnSeq.current += 1
      const mine = turnSeq.current
      setOverlay(null)
      armedSpeaking.current = null

      const whole = (response.replies ?? [])
        .map((item) => item.reply.trim())
        .filter((text) => text.length > 0)
        .join(' ')

      if (voice.isConnected) {
        speech.expectSoon()
        speechDispatchDone.current = true
      } else {
        speak(response.audio_url)
      }

      // 비스트리밍 턴은 turn id 가 없다 — 다시 듣기는 mp3 주소로만 된다.
      recordTurnVoice(key, {
        turnId: null,
        voiced: Boolean(response.audio_url) || sentTts,
        fileUrl: response.audio_url ?? null,
      })

      if (whole.length > 0) {
        pickFollowupClip(whole, mine)
        setPresenting(true)
        void presentCanonicalSubtitle(whole, mine).then((ok) => {
          if (!ok) return
          recordTurnVoice(key, { landed: true })
          onReplyLandedRef.current?.()
        })
      }
    },
    [
      characterId,
      pickFollowupClip,
      presentCanonicalSubtitle,
      recordTurnVoice,
      setPresenting,
      speak,
      speech,
      stage,
      voice,
      voiceChannel,
    ],
  )

  /* ------------------------------ 전송 ------------------------------ */

  const invalidateOpening = useCallback(() => {
    openingGeneration.current.invalidate()
    openingAbort.current?.abort()
    openingAbort.current = null
  }, [])

  /**
   * 한 마디 보낸다. `isSending` 은 **접수 왕복**이 겹치는 것만 막는다 — 캐릭터가 말하는 중인지는
   * 보지 않는다(끼어들 수 있어야 한다). 끼어들면 `stopSpeech()` 가 하던 말을 끊는다.
   */
  const send = useCallback(
    async (text: string): Promise<boolean> => {
      const trimmed = text.trim()
      if (trimmed.length === 0 || isSending) return false

      // 전송은 확실한 사용자 제스처다 — 잠든 AudioContext 를 깨워 둔다.
      ensureAudioContext()
      stopSpeech()
      invalidateOpening()
      // 보내는 순간 추천은 무효다 — 답변이 오기를 기다렸다 감추지 않는다.
      hideReplySuggestions()
      beginSubtitleTurn()
      const mineId = appendMessage(true, trimmed)
      lastUserMessage.current = trimmed
      setIsSending(true)

      const controller = new AbortController()
      abort.current = controller

      try {
        try {
          await streamTurn(trimmed, controller.signal)
          return true
        } catch (error) {
          if (error instanceof StreamError && error.isFinalRefusal) {
            // 하루 대화 한도 등 — 예전 경로로 내려가도 같은 거절이다. 바로 아래에서 처리한다.
            throw error
          } else if (error instanceof StreamError && error.shouldFallBack) {
            // 위임 대상이 아니거나 서버가 스트림을 껐다. 예전 경로로 내려간다.
          } else if (streamedThisTurn.current) {
            // 대사를 이미 받아 화면과 음성에 썼다. 다시 보내면 같은 말을 두 번 한다.
            throw error
          } else if (error instanceof DOMException && error.name === 'AbortError') {
            return false
          }
        }
        await legacyTurn(trimmed, controller.signal)
        return true
      } catch (error) {
        if (error instanceof DOMException && error.name === 'AbortError') return false
        // 크레딧 소진 — 서버가 스트림 전에 거절했다. 접수되지 않은 말은 걷고 화면이 막을 띄운다.
        if (creditShortageOf(error)) {
          resetTurnSubtitle()
          removeMessages([mineId])
          onInsufficientCreditRef.current?.(trimmed)
          return false
        }
        // 오늘 대화를 다 썼다 — 오류가 아니라 하루의 끝이다. 통화를 접는 일은 화면이 맡는다.
        const limit = webLimitOf(error)
        if (limit?.kind === 'reply') {
          onDailyReplyLimitRef.current?.()
          return false
        }
        // 통화 안의 입력은 막히지 않아야 한다. 그래도 왔다면 코드 대신 읽을 수 있는 안내를 띄운다.
        if (limit?.kind === 'textChatDisabled') {
          setErrorMessage(TEXT_CHAT_DISABLED_MESSAGE)
          return false
        }
        // 스트림 오류의 message 는 진단용 코드(STREAM_RETRY_EXHAUSTED 등)라 화면에는 일반 문구를 띄운다.
        setErrorMessage(
          error instanceof StreamError || !(error instanceof Error) ? 'error.chatServerUnavailable' : error.message,
        )
        return false
      } finally {
        abort.current = null
        setIsSending(false)
      }
    },
    [
      appendMessage,
      beginSubtitleTurn,
      hideReplySuggestions,
      invalidateOpening,
      isSending,
      legacyTurn,
      removeMessages,
      resetTurnSubtitle,
      stopSpeech,
      streamTurn,
    ],
  )

  /* ------------------------------ 오프닝 ------------------------------ */

  /**
   * 캐릭터가 먼저 말을 건다(turn 0) — iOS `loadGreetingIfNeeded`.
   *
   * 첫 마디는 다른 턴과 같은 스트림으로 오고, 소리도 다른 턴처럼 **회선**으로 온다(저작 첫 마디는
   * 서버가 발행해 둔 소리를 흘린다 — 2026-09-17 부터 파일 주소는 오지 않는다). 그래서 회선이 붙기를
   * 최대 2초 기다려 `ttsClientId` 를 싣는다(못 붙으면 글자만 온다 — 다른 턴과 같은 폴백).
   * 서버가 이 기능을 꺼 뒀거나 이미 대화가 시작된 run 이면 조용히 넘어간다.
   */
  const startOpening = useCallback(
    async () => {
      if (messagesRef.current.length > 0 || isSending) return
      const generation = openingGeneration.current.token
      const alive = () =>
        openingGeneration.current.accepts(generation) && messagesRef.current.length === 0 && !isSending

      for (let i = 0; i < 20 && !voice.isConnected; i += 1) {
        if (!alive()) return
        await new Promise<void>((resolve) => setTimeout(resolve, 100))
      }
      if (!alive()) return

      resetTurnSubtitle()
      beginSubtitleTurn()
      const key = turnKey.current
      const ttsClientId = voiceChannel()
      const sentTts = ttsClientId !== null
      if (import.meta.env.DEV) {
        console.info('[call:tts-request]', {
          kind: 'opening',
          requested: sentTts,
          voiceConnected: voice.isConnected,
        })
      }
      const controller = new AbortController()
      openingAbort.current = controller
      setIsOpening(true)
      try {
        const { turnId } = await runConversationTurn(
          {
            kind: 'opening',
            characterRef: String(characterId),
            ttsClientId,
            signal: controller.signal,
          },
          (effect) => {
            if (!openingGeneration.current.accepts(generation)) return
            applyTurnEffect(effect)
          },
        )
        if (import.meta.env.DEV) console.info('[call:tts-request]', { kind: 'opening', accepted: true, turnId })
        recordTurnVoice(key, { turnId, voiced: sentTts })
        // 첫 마디도 하나의 확정 턴이다 — 일반 턴과 같은 계약으로 청한다.
        if (!controller.signal.aborted && openingGeneration.current.accepts(generation)) {
          beginReplySuggestions(turnId)
        }
      } catch (error) {
        // 첫 마디는 없어도 통화는 된다. 화면에 오류를 띄우지 않는다.
        // 단 "이미 대화가 오간 run" 이면 화면이 서버와 어긋난 것이라 그대로 두면 안 된다.
        if (error instanceof StreamError && error.code === 'OPENING_ALREADY_PLAYED' && openingGeneration.current.accepts(generation)) {
          resetTurnSubtitle()
          onOpeningAlreadyPlayedRef.current?.()
        } else if (creditShortageOf(error) && openingGeneration.current.accepts(generation)) {
          // 첫 마디부터 크레딧이 모자라다 — 충전 뒤 화면이 다시 청한다.
          resetTurnSubtitle()
          onInsufficientCreditRef.current?.(null)
        } else if (webLimitOf(error)?.kind === 'reply' && openingGeneration.current.accepts(generation)) {
          // 첫 마디부터 하루 한도에 걸렸다 — 이 통화에서는 더 나눌 대화가 없다.
          resetTurnSubtitle()
          onDailyReplyLimitRef.current?.()
        }
      } finally {
        if (openingAbort.current === controller) openingAbort.current = null
        setIsOpening(false)
      }
    },
    [
      applyTurnEffect,
      beginReplySuggestions,
      beginSubtitleTurn,
      characterId,
      isSending,
      recordTurnVoice,
      resetTurnSubtitle,
      voice,
      voiceChannel,
    ],
  )

  /* ---------------------------- 정리/리셋 ---------------------------- */

  /** 정산이 준 마지막 대사(final_dialogue)를 같은 속도로 흘려보낸다. 끝날 때까지 기다린다. */
  const presentFinalDialogue = useCallback(
    async (text: string) => {
      beginSubtitleTurn()
      turnSeq.current += 1
      const turn = turnSeq.current
      setPresenting(true)
      await presentCanonicalSubtitle(text, turn)
    },
    [beginSubtitleTurn, presentCanonicalSubtitle, setPresenting],
  )

  /**
   * 이어하기 — 나갔다 돌아온 판의 전사(`GET /calls/{id}` session.messages)를 그대로 깐다.
   *
   * 내 발화 수가 곧 `usedTurns` 라 남은 턴도 같이 맞춰진다. 지난 소리는 이 화면이 받은 게 아니라
   * 다시 듣기 대상이 아니다 — 턴 키를 -1(지난 통화 줄과 같은 값)로 둔다. 자막에는 마지막 턴만
   * 보이도록 그 턴의 ID 만 펼치기 범위에 넣는다. 메시지가 깔리면 `startOpening` 은 알아서 건너뛴다.
   */
  const restore = useCallback(
    (rows: readonly { fromMe: boolean; text: string; turnNo: number }[], restoredAffinity: StreamAffinity | null = null) => {
      invalidateOpening()
      replyHistory.current.beginTurn()
      const lastTurn = rows.at(-1)?.turnNo
      const restored: CallMessage[] = []
      for (const row of rows) {
        const text = row.text.trim()
        if (!text) continue
        const id = nextId.current++
        if (row.turnNo === lastTurn) replyHistory.current.record(id)
        restored.push({ id, fromMe: row.fromMe, text, turnKey: -1 })
      }
      commitMessages(restored)
      // 다음 평가가 오기 전까지 게이지가 0 으로 떨어져 보이지 않게, 이 판의 점수로 채운다.
      setAffinity(restoredAffinity)
    },
    [commitMessages, invalidateOpening],
  )

  /**
   * 크레딧 소진 — 하던 말과 진행 중인 응답을 모두 멈춘다. 대화 기록은 그대로 둔다(충전 뒤 이어간다).
   * 흐르던 꼬리 자막·초안은 걷고, 추천도 걷는다.
   */
  const halt = useCallback(() => {
    invalidateOpening()
    abort.current?.abort()
    stopSpeech()
    hideReplySuggestions()
    resetTurnSubtitle()
    releaseOverlayBandwidth()
    setOverlay(null)
  }, [hideReplySuggestions, invalidateOpening, releaseOverlayBandwidth, resetTurnSubtitle, stopSpeech])

  /** 재도전 — 턴과 자막·오프닝 상태를 비운다(iOS restartConversation 의 이 훅 몫). */
  const reset = useCallback(() => {
    affinityPoll.current?.abort()
    invalidateOpening()
    hideReplySuggestions()
    abort.current?.abort()
    activePacer.current?.reset()
    activePacer.current = null
    subtitleTurn.current.complete()
    replyHistory.current.beginTurn()
    setProvisionalSubtitle(null)
    setPresenting(false)
    turnSeq.current += 1
    turnKey.current += 1
    voiceTurnsRef.current = {}
    setVoiceTurns({})
    setAffinity(null)
    nextId.current = 1
    commitMessages([])
    releaseOverlayBandwidth()
    setOverlay(null)
    armedSpeaking.current = null
    pickedFor.current = null
    lastUserMessage.current = ''
    audio.current?.pause()
    audio.current = null
  }, [commitMessages, hideReplySuggestions, invalidateOpening, releaseOverlayBandwidth, setPresenting])

  useEffect(
    () => () => {
      affinityPoll.current?.abort()
      abort.current?.abort()
      openingAbort.current?.abort()
      activePacer.current?.reset()
      audio.current?.pause()
      audio.current = null
    },
    [],
  )

  return {
    messages,
    /** 현재 대화 턴의 메시지 ID(사용자 발화 + 캐릭터 문장). 펼치기 전 자막은 이 중 마지막. */
    turnMessageIds,
    /** 턴 키 → 소리 출처. 다시 듣기 버튼이 `domain/callTurnVoice` 로 읽는다. */
    voiceTurns,
    affinity,
    provisionalSubtitle,
    usedTurns,
    isSending,
    isOpening,
    subtitlePresenting,
    errorMessage,
    clearError: () => setErrorMessage(null),
    overlay,
    actionLoading,
    handleOverlayEnded,
    handleOverlayReady,
    playActionClip,
    send,
    startOpening,
    invalidateOpening,
    /** 확정 턴 뒤의 추천(최대 3). 비어 있으면 영역을 그리지 않는다. */
    suggestions: suggestionItems,
    suggestionsLoading: suggestionState.status === 'loading',
    suggestionTurnId: suggestionState.status === 'hidden' ? null : suggestionState.turnId,
    /** 통화 종료처럼 훅 밖에서 추천만 먼저 걷어야 할 때. */
    hideSuggestions: hideReplySuggestions,
    presentFinalDialogue,
    stopSpeech,
    halt,
    restore,
    reset,
  }
}

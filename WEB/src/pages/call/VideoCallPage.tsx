import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { useNavigate, useParams, useSearchParams } from 'react-router-dom'
import { ConfirmDialog } from '../../components/ConfirmDialog'
import { GuestGate } from '../../components/GuestGate'
import { Icon } from '../../components/Icon'
import { Sheet } from '../../components/Sheet'
import { CallActionSheet } from '../../call/CallActionSheet'
import { CallResultView, type CallOutcome } from '../../call/CallResultView'
import { WardrobeSheet } from '../../call/WardrobeSheet'
import { CallVideoStage } from '../../call/media/CallVideoStage'
import { callMediaCache } from '../../call/media/callMediaCache'
import { RtcVoiceSession } from '../../call/rtc/rtcVoiceSession'
import { SpeechActivity } from '../../call/rtc/speechActivity'
import { peekAudioContext } from '../../call/rtc/audioContext'
import { PROVISIONAL_SUBTITLE_ID, useCallTurn, type CallMessage } from '../../call/useCallTurn'
import { useVoiceReplay } from '../../call/useVoiceReplay'
import { voiceSessionHandoff } from '../../call/voiceSessionHandoff'
import { callApi } from '../../api/callApi'
import { characterApi } from '../../api/characterApi'
import { conversationApi } from '../../api/conversationApi'
import { ApiError } from '../../api/client'
import type { CallAction, CallClips, CallStageOption, ConversationMessage } from '../../api/types'
import { ACTION_PLAY_DELAY_MS, GIRLFRIEND_STAGE, TURN_WRAPUP_PROMPT_DELAY_MS } from '../../config/constants'
import type { CallStage } from '../../domain/callStage'
import { canReplay, replayAnchors, replaySource, type ReplaySource } from '../../domain/callTurnVoice'
import { buildCallStageCatalog, type CallStageCatalog } from '../../domain/callStageCatalog'
import { guestTurnLimit, stageBadgeText, turnLimit } from '../../domain/callMission'
import { guestCallGate } from '../../domain/guestGates'
import { useAuthStore } from '../../stores/authStore'
import { remoteConfig } from '../../stores/remoteConfigStore'
import { useStageStore } from '../../stores/stageStore'
import './VideoCallPage.css'

/**
 * 영상통화. iOS `VideoCallView` 대응 — 이 앱에서 가장 많은 것이 동시에 도는 화면이다.
 *
 * ## 마운트 때 하는 일
 *  - 연결 화면이 열어 둔 회선을 이어받는다(`voiceSessionHandoff`). 없으면(새로고침 직행) 스스로 연다.
 *  - 포스터·옷장 카탈로그·클립·행동 로드, 남은 클립은 **배경 줄**(`startDraining`)로.
 *  - `POST /conversations/{id}/calls` — 이번 판이 몇 단계에 도전하는지 서버가 박아 둔다.
 *    게스트 통화 횟수 초과(403 GUEST_CALL_LIMIT_REACHED)면 게스트 벽.
 *  - 첫 마디: 캐릭터가 먼저 말을 건다(turn 0, `opening:stream`). 미리 합성한 소리가 있으면 그걸 튼다.
 *
 * ## 언마운트 때 하는 일
 *  speechActivity detach · 타이머 clear · 배경 다운로드 중단 · voice.close(+DELETE session) ·
 *  AudioContext close. 탭을 닫는 경우는 `pagehide` 에서 `keepalive` DELETE 로 보낸다.
 *
 * ## 뒤로가기
 *  connecting → video 가 replace 라 히스토리는 픽커 경유 [원래, 픽커, 통화] / 직행 [원래, 통화].
 *  둘 다 `navigate(-1)` — 픽커로 돌아간다(iOS videoCallReturnScreen = .callStagePicker). 재도전·다음
 *  단계를 바로 잇기 위해서다. 새로고침으로 히스토리가 비었으면 픽커(직행이면 채팅)로 replace.
 *
 *  미션 통화의 나가기는 한 번 묻는다 — 도전권은 들어온 순간 이미 나갔다(iOS bb517df). 나가면
 *  서버에도 판을 닫으라고 알린다(`abandon`, iOS aa36697). 여자친구 자유 통화는 확인 없이
 *  바로 끊는다. 브라우저 뒤로가기(popstate)는 확인창을 못 태운다 — README "웹이라서 다른 것".
 */
type GuestBlock = { kind: 'calls'; limit: number } | { kind: 'turns'; limit: number }

export default function VideoCallPage() {
  const { characterId = '' } = useParams()
  const [searchParams] = useSearchParams()
  const navigate = useNavigate()
  const numericId = Number.parseInt(characterId, 10)
  const stageIndex = Number.parseInt(searchParams.get('stage') ?? '', 10) || null
  const isDirect = searchParams.get('direct') === '1'
  const handoffKey = searchParams.get('voice')

  const goBackFromCall = useCallback(() => {
    const depth = (window.history.state as { idx?: number } | null)?.idx ?? 0
    if (depth >= 1) navigate(-1)
    else navigate(isDirect ? '/chat' : `/call/${characterId}/stage`, { replace: true })
  }, [characterId, isDirect, navigate])

  const applyStage = useStageStore((state) => state.applyOne)
  const memberStage = useStageStore((state) => {
    const value = state.stages[characterId]
    return value !== undefined && value > 0 ? value : null
  })
  const isGirlfriend = memberStage === GIRLFRIEND_STAGE
  const isGuest = useAuthStore((state) => state.status === 'guest')

  /* --------------------------- 실시간 층 --------------------------- */

  // 연결 화면이 열어 둔 회선을 이어받는다. key 로 페이지가 리마운트되므로 통화마다 새것이다.
  const voice = useMemo(
    () => (handoffKey ? voiceSessionHandoff.claim(handoffKey) : null) ?? new RtcVoiceSession(),
    [handoffKey],
  )
  const speech = useMemo(() => new SpeechActivity(), [])

  const [isConnected, setIsConnected] = useState(false)
  /** 장식용 마이크 토글(iOS 패리티). 켜면 "말하는 중" 배지가 뜬다. */
  const [micOn, setMicOn] = useState(false)
  /**
   * 스피커. 이 통화에만 사는 상태다(페이지가 통화마다 리마운트된다) — **음소거만** 한다.
   * 회선은 Gain 0, 파일은 `<audio muted>`. 서버에 보내는 것도, 다시 듣기도 그대로다.
   */
  const [speakerOn, setSpeakerOn] = useState(true)

  useEffect(() => {
    voice.setSpeakerEnabled(speakerOn)
  }, [speakerOn, voice])

  /* ------------------------------ 상태 ------------------------------ */

  const [name, setName] = useState('')
  const [posterUrl, setPosterUrl] = useState<string | null>(null)
  const [clips, setClips] = useState<CallClips | null>(null)
  const [actions, setActions] = useState<CallAction[]>([])
  const [mood, setMood] = useState('good')
  const [cacheGeneration, setCacheGeneration] = useState(0)
  const [showSubtitle, setShowSubtitle] = useState(true)
  const [showActions, setShowActions] = useState(false)
  const [showTranscript, setShowTranscript] = useState(false)
  const [historyExpanded, setHistoryExpanded] = useState(false)
  const [historyAtBottom, setHistoryAtBottom] = useState(true)
  /** 여자친구 자유 통화의 지난 통화. 이번 통화 turn.messages 와 섞지 않는다. */
  const [pastCallMessages, setPastCallMessages] = useState<CallMessage[]>([])
  const [input, setInput] = useState('')
  const [didConfess, setDidConfess] = useState(false)
  const [showConfessConfirm, setShowConfessConfirm] = useState(false)
  const [showGuestConfess, setShowGuestConfess] = useState(false)
  const [showLeaveConfirm, setShowLeaveConfirm] = useState(false)
  const [showWrapUpConfirm, setShowWrapUpConfirm] = useState(false)
  const [guestBlock, setGuestBlock] = useState<GuestBlock | null>(null)
  const [result, setResult] = useState<CallOutcome | null>(null)
  const [wrappingUp, setWrappingUp] = useState(false)
  const [callState, setCallState] = useState<'starting' | 'ready' | 'error'>('starting')
  const [callError, setCallError] = useState<'start' | 'finish' | null>(null)
  const [isFinishing, setIsFinishing] = useState(false)
  const [resultVideoUrl, setResultVideoUrl] = useState<string | null>(null)
  const [nextStageAfterSuccess, setNextStageAfterSuccess] = useState<CallStage | null>(null)

  /** 통화 중에 갈아입은 단계. null 이면 아직 시작값 그대로다. */
  const [liveStage, setLiveStage] = useState<CallStage | null>(null)
  const [wardrobe, setWardrobe] = useState<CallStageOption[]>([])
  const [wardrobeCatalog, setWardrobeCatalog] = useState<CallStageCatalog | null>(null)
  const [showWardrobe, setShowWardrobe] = useState(false)

  const activeStage: CallStage | null = useMemo(() => {
    if (liveStage) return liveStage
    if (stageIndex === null) return null
    return wardrobeCatalog?.stage(stageIndex) ?? { index: stageIndex, name: `스테이지 ${stageIndex}`, isUnlocked: true, isCleared: false, isPlayable: true }
  }, [liveStage, stageIndex, wardrobeCatalog])
  const activeIndex = activeStage?.index ?? stageIndex

  const callId = useRef<number | null>(null)
  const startingCall = useRef(false)
  const timers = useRef<number[]>([])
  const finishing = useRef(false)
  const resultRef = useRef<CallOutcome | null>(null)
  const didConfessRef = useRef(false)
  const wrappingUpRef = useRef(false)
  const usedTurnsRef = useRef(0)
  const finishRef = useRef<(guess: boolean) => void>(() => {})
  const nextStageGeneration = useRef(0)
  const historyList = useRef<HTMLDivElement | null>(null)
  const openedOpening = useRef(false)

  const maxTurns = turnLimit(remoteConfig.int)
  const guestLimit = guestTurnLimit(remoteConfig.int)

  /**
   * 정산 없이 나간다 — 서버에 판을 닫으라고 알리고 바로 떠난다(iOS leaveWithoutSettling).
   * 결과 화면을 본 뒤의 나가기(result !== null)는 이미 정산된 판이라 그냥 `goBackFromCall`.
   */
  const leaveWithoutSettling = useCallback(() => {
    if (callId.current !== null) callApi.abandon(callId.current)
    goBackFromCall()
  }, [goBackFromCall])

  useEffect(() => {
    resultRef.current = result
  }, [result])
  useEffect(() => {
    wrappingUpRef.current = wrappingUp
  }, [wrappingUp])

  /* ---------------------- 무드 전환 → idle 프리페치 ---------------------- */

  const onMoodChange = useCallback(
    (next: string) => {
      setMood(next)
      const pool = clips?.idle?.[next] ?? []
      callMediaCache.prefetch(pool.map((clip) => clip.url).filter(Boolean))
    },
    [clips],
  )

  /**
   * 마지막 턴의 답까지 **듣고 나면** 결과를 볼지 묻는다 — iOS `finishIfTurnsExhausted`(9ebcb96).
   * 자막이 다 흐른 뒤 5초 → "10번의 대화를 모두 썼어요" 팝업 → [결과 보기]를 눌러야 정산으로 간다.
   * 저절로 넘어가면 마지막 대사를 곱씹을 틈도, 막판에 고백할 틈도 사용자가 정할 수 없다.
   */
  const onReplyLanded = useCallback(() => {
    if (resultRef.current !== null || finishing.current || wrappingUpRef.current || didConfessRef.current) return
    if (isGirlfriend) return
    if (usedTurnsRef.current < maxTurns) return
    const id = window.setTimeout(() => {
      // 5초 사이에 고백했거나 나갔으면 묻지 않는다.
      if (resultRef.current !== null || finishing.current || wrappingUpRef.current || didConfessRef.current) return
      setShowWrapUpConfirm(true)
    }, TURN_WRAPUP_PROMPT_DELAY_MS)
    timers.current.push(id)
  }, [isGirlfriend, maxTurns])

  /** 팝업의 [결과 보기] — 정산 대기 덮개 → 종료 API. */
  const confirmWrapUp = useCallback(() => {
    setShowWrapUpConfirm(false)
    setWrappingUp(true)
    wrappingUpRef.current = true
    finishRef.current(false)
  }, [])

  const turn = useCallTurn({
    characterId: numericId,
    stage: activeIndex,
    voice,
    speech,
    speakerEnabled: speakerOn,
    onMoodChange,
    onReplyLanded,
  })

  /** 지나간 대사 다시 듣기. 회선 밖 `<audio>` 라 살아 있는 회선은 건드리지 않는다. */
  const replay = useVoiceReplay({ characterId: numericId, speech })

  useEffect(() => {
    usedTurnsRef.current = turn.usedTurns
  }, [turn.usedTurns])

  /* ------------------------------ 세션 ------------------------------ */

  /** 서버 통화 행을 만든 뒤에만 메시지와 고백을 허용한다. 성공하면 첫 마디를 요청한다. */
  const startCallSession = useCallback(async () => {
    if (startingCall.current || callId.current !== null) return
    startingCall.current = true
    setCallState('starting')
    setCallError(null)
    try {
      const session = await callApi.start(numericId)
      callId.current = session.call_id
      setCallState('ready')
      return true
    } catch (error) {
      if (error instanceof ApiError && error.status === 403 && error.code === 'GUEST_CALL_LIMIT_REACHED') {
        // 재시도로 풀릴 일이 아니다 — 무엇을 하면 되는지를 말해야 한다.
        const limit = typeof error.payload.limit === 'number' ? error.payload.limit : 3
        setGuestBlock({ kind: 'calls', limit })
        setCallState('error')
        return false
      }
      setCallState('error')
      setCallError('start')
      return false
    } finally {
      startingCall.current = false
    }
  }, [numericId])

  /* ------------------------------ 마운트 ------------------------------ */

  useEffect(() => {
    const dispose = voice.subscribe((state) => setIsConnected(state === 'connected'))
    return dispose
  }, [voice])

  // 회선이 다시 붙으면(자동 재연결) analyser 도 새것이다 — 끊긴 동안은 낡은 노드를 물고 있지 않게 뗀다.
  useEffect(() => {
    speech.attach(isConnected ? voice.analyserNode : null)
  }, [isConnected, speech, voice])

  useEffect(() => {
    speech.start()
    return () => {
      speech.detach()
    }
  }, [speech])

  useEffect(() => callMediaCache.onChange(() => setCacheGeneration((v) => v + 1)), [])

  useEffect(() => {
    if (!Number.isFinite(numericId)) return
    const controller = new AbortController()

    // 포스터·옷장 카탈로그·첫 대사 음성 주소. 같은 응답 하나로 다 챙긴다.
    void characterApi
      .profile(numericId, controller.signal)
      .then((detail) => {
        setName(detail.name ?? '')
        setPosterUrl(detail.profile_photo_url)
        setWardrobe(detail.stages ?? [])
        try {
          setWardrobeCatalog(buildCallStageCatalog(detail))
        } catch {
          setWardrobeCatalog(null)
        }
      })
      .catch(() => {})

    // 앞 화면에서 고른 단계의 세트. 연결 화면이 이미 앞부분을 받아 두었다 — 남은 것만 배경 줄로.
    void callApi
      .clips(numericId, stageIndex, controller.signal)
      .then((loaded) => {
        setClips(loaded)
        const idle = loaded.idle?.good ?? Object.values(loaded.idle ?? {}).flat()
        const background = [
          ...(loaded.reaction ?? []).map((clip) => clip.url),
          ...idle.map((clip) => clip.url),
          ...(loaded.speaking ?? []).map((clip) => clip.url),
          ...(loaded.followup ?? []).map((clip) => clip.url),
        ].filter((url) => url && !callMediaCache.isCached(url))
        callMediaCache.startDraining(background)
      })
      .catch(() => {})

    void callApi
      .actions(numericId, stageIndex, controller.signal)
      .then((loaded) => {
        setActions(loaded)
        callMediaCache.prefetch(loaded.map((action) => action.url))
      })
      .catch(() => {})

    // 회선을 이어받지 못했으면(새로고침 직행) 여기서 연다.
    void voice.connect()

    // 통화가 곧 미션이다. 시작을 서버에 남겨야 끝날 때 단계를 올릴 수 있다.
    void startCallSession()

    return () => controller.abort()
  }, [isGirlfriend, numericId, stageIndex, startCallSession, voice])

  // 첫 마디는 클립 준비를 기다리지 않는다. 통화 행이 만들어지면 바로.
  // 소리는 스트림이 같이 실어 온다(저작 첫 마디의 audioUrl) — 미리 받아 둘 것이 없다.
  useEffect(() => {
    if (callState !== 'ready' || openedOpening.current) return
    openedOpening.current = true
    void turn.startOpening()
    // turn.startOpening 은 안정적이지 않아도 한 번만 부르면 된다.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [callState])

  // 미션 통화는 이번 판만 보여 준다. 지난 이력을 불러오면 턴·오프닝이 섞인다.
  // 이번 통화 id 가 있어야 직전 통화를 "안 끝난 통화"로 오인하지 않는다.
  // abandon 은 call_end 를 남기지 않으므로, 추정으로 빼면 직전 통화가 사라진다.
  useEffect(() => {
    if (!isGirlfriend || !Number.isFinite(numericId) || callState !== 'ready') return
    const currentCallID = callId.current
    if (currentCallID == null) return
    const controller = new AbortController()
    void conversationApi
      .messages(numericId, 30, controller.signal)
      .then((rows) => {
        const mapped = mapPastCallMessages(rows, currentCallID)
        setPastCallMessages(mapped)
        // 이번 통화 첫 마디가 오기 전에 목록이 비어 보이지 않게, 지난 이력이 있으면 펼친다.
        if (mapped.length > 0) setHistoryExpanded(true)
      })
      .catch(() => {
        if (!controller.signal.aborted) setPastCallMessages([])
      })
    return () => controller.abort()
  }, [isGirlfriend, numericId, callState])

  /* ------------------------------ 정리 ------------------------------ */

  useEffect(() => {
    const onPageHide = () => {
      voice.close({ keepalive: true })
    }
    window.addEventListener('pagehide', onPageHide)

    return () => {
      window.removeEventListener('pagehide', onPageHide)
      for (const id of timers.current) window.clearTimeout(id)
      timers.current = []
      // 통화를 나갔는데 계속 받고 있으면 수백 MB 를 그냥 흘린다.
      callMediaCache.stopDraining()
      voice.close()
      if (handoffKey) voiceSessionHandoff.release(handoffKey)
      void peekAudioContext()?.close()
    }
  }, [handoffKey, voice])

  /* ------------------------------ 파생 ------------------------------ */

  const usedTurns = turn.usedTurns
  const remainingTurns = Math.max(maxTurns - usedTurns, 0)
  /** 턴을 다 썼는가. 여자친구는 미션이 아니라 그냥 통화라 턴 개념이 없다. */
  const turnsExhausted = !isGirlfriend && usedTurns >= maxTurns
  const canConfess =
    !isGirlfriend &&
    callState === 'ready' &&
    !isFinishing &&
    !didConfess &&
    !turn.isSending &&
    !turn.subtitlePresenting &&
    // 턴을 쌓아야 열리던 조건은 뺐다(iOS bb517df) — 잠긴 이유가 화면에 드러나지 않아 고장으로 읽혔고,
    // 몇 마디 만에 고백하는 것도 이 판의 선택이다.
    remainingTurns > 0
  /**
   * 막는 것은 **보낼 수 없는 상태**뿐이다 — 말하는 중에도 끼어들 수 있다(접수 왕복 중복만 isSending 이 막는다).
   * 예외는 첫 마디다. 첫 마디 스트림이 열려 있는 동안(`isOpening`)은 끼어들지 않는다.
   */
  const canSend =
    input.trim().length > 0 &&
    callState === 'ready' &&
    !isFinishing &&
    !didConfess &&
    !turnsExhausted &&
    !turn.isSending &&
    !turn.isOpening

  const idleUrls = useMemo(() => {
    void cacheGeneration
    const pool = clips?.idle?.[mood] ?? []
    const resolved = pool.length > 0 ? pool : Object.values(clips?.idle ?? {}).flat()
    return resolved.map((clip) => callMediaCache.playbackUrl(clip.url))
  }, [clips, mood, cacheGeneration])

  /** 현재 대화 턴의 메시지 + 흐르는 꼬리(가상 -2). */
  const currentTurnMessages = useMemo<CallMessage[]>(() => {
    const ids = new Set(turn.turnMessageIds)
    const current = turn.messages.filter((message) => ids.has(message.id))
    if (turn.provisionalSubtitle)
      current.push({ id: PROVISIONAL_SUBTITLE_ID, fromMe: false, text: turn.provisionalSubtitle, turnKey: -1 })
    return current
  }, [turn.messages, turn.turnMessageIds, turn.provisionalSubtitle])

  /** 펼쳤을 때 — 이번 통화에서 나눈 말. 지난 이력은 목록을 그릴 때만 앞에 붙인다. */
  const currentCallHistoryMessages = useMemo<CallMessage[]>(() => {
    const all = [...turn.messages]
    if (turn.provisionalSubtitle)
      all.push({ id: PROVISIONAL_SUBTITLE_ID, fromMe: false, text: turn.provisionalSubtitle, turnKey: -1 })
    return all
  }, [turn.messages, turn.provisionalSubtitle])

  const expandedMessages = useMemo<CallMessage[]>(() => {
    if (pastCallMessages.length === 0) return currentCallHistoryMessages
    return [
      ...pastCallMessages,
      { id: PAST_CALL_DIVIDER_ID, fromMe: false, text: '이번 통화', kind: 'divider', turnKey: -1 },
      ...currentCallHistoryMessages,
    ]
  }, [pastCallMessages, currentCallHistoryMessages])

  /** 다시 듣기 버튼이 붙는 자리 — 턴마다 마지막 캐릭터 문장 하나. */
  const anchors = useMemo(() => replayAnchors(turn.messages), [turn.messages])
  const replayGate = {
    isSending: turn.isSending,
    isOpening: turn.isOpening,
    subtitlePresenting: turn.subtitlePresenting,
    speaking: replay.speaking,
  }
  /** 이 버블의 소리를 지금 누를 수 있는가 + 눌렀을 때 무엇을 할지. */
  const replayFor = (message: CallMessage): { source: ReplaySource | null; disabled: boolean; active: boolean } => {
    const source = anchors.has(message.id) ? replaySource(turn.voiceTurns[message.turnKey]) : null
    return {
      source,
      disabled: !canReplay(source, replayGate),
      active: replay.active?.turnKey === message.turnKey,
    }
  }

  const latest = currentTurnMessages[currentTurnMessages.length - 1] ?? null
  const latestReplay = latest ? replayFor(latest) : { source: null, disabled: true, active: false }
  const canExpandHistory = pastCallMessages.length > 0 || currentCallHistoryMessages.length > 1

  // 펼친 목록은 맨 아래에 붙어 있을 때만 따라간다. 위로 올려 읽는 중이면 밀어내지 않는다.
  useEffect(() => {
    const node = historyList.current
    if (!node || !historyExpanded || !historyAtBottom) return
    node.scrollTop = node.scrollHeight
  }, [historyExpanded, historyAtBottom, expandedMessages])

  const showsWardrobeButton = isGirlfriend && wardrobe.filter((option) => option.unlocked ?? true).length > 1

  /* ------------------------------ 동작 ------------------------------ */

  /** 성공 뒤 다음 단계 — 프로필을 다시 받아 카탈로그의 다음 playable 을 고른다(iOS refreshNextStage). */
  const refreshNextStage = useCallback(
    async (completedStage: number, generation: number) => {
      try {
        const detail = await characterApi.profile(numericId)
        const catalog = buildCallStageCatalog(detail)
        if (generation !== nextStageGeneration.current) return
        if (detail.stage !== undefined) applyStage(characterId, detail.stage)
        setNextStageAfterSuccess(catalog.nextPlayable(completedStage))
      } catch {
        if (generation !== nextStageGeneration.current) return
        setNextStageAfterSuccess(null)
      }
    },
    [applyStage, characterId, numericId],
  )

  /**
   * 통화를 끝내고 결과 화면으로 넘어간다 — iOS `finishConversation`.
   * 판정은 서버 몫이다. 정산이 준 마지막 대사는 같은 속도로 흘려보낸 뒤 결과를 연다.
   */
  const finishConversation = useCallback(
    (guess: boolean) => {
      if (resultRef.current !== null || finishing.current || turn.isSending || turn.subtitlePresenting) return
      finishing.current = true
      setIsFinishing(true)
      setCallError(null)

      const id = callId.current
      if (id === null) {
        finishing.current = false
        setIsFinishing(false)
        setCallState('error')
        setCallError('start')
        return
      }

      void (async () => {
        try {
          const outcome = await callApi.end(id, guess)
          const cleared = outcome.mission_cleared ?? guess
          if (outcome.final_dialogue && outcome.final_dialogue.length > 0) {
            await turn.presentFinalDialogue(outcome.final_dialogue)
          }
          if (outcome.stage !== null && outcome.stage !== undefined) applyStage(characterId, outcome.stage)
          setResultVideoUrl(outcome.result_video_url ?? null)
          callId.current = null
          setCallError(null)
          const completedStage = outcome.mission_stage ?? activeIndex ?? 0
          nextStageGeneration.current += 1
          const generation = nextStageGeneration.current
          setNextStageAfterSuccess(null)
          setResult(cleared ? 'success' : 'fail')
          finishing.current = false
          setIsFinishing(false)
          if (cleared) await refreshNextStage(completedStage, generation)
        } catch {
          // 같은 id 를 보존한다. 종료 API 가 멱등이라 재시도가 안전하다.
          finishing.current = false
          setIsFinishing(false)
          setCallError('finish')
        }
      })()
    },
    [activeIndex, applyStage, characterId, refreshNextStage, turn],
  )

  useEffect(() => {
    finishRef.current = finishConversation
  }, [finishConversation])

  // 결과가 준비되면 안내 층을 걷고, 통화 소리를 끊는다 — 결말 영상 위로 목소리가 겹치지 않게.
  useEffect(() => {
    if (result === null) return
    setWrappingUp(false)
    wrappingUpRef.current = false
    turn.stopSpeech()
    replay.stop()
    voice.close()
    // turn.stopSpeech 는 안정적이지 않지만 result 변화에만 반응하면 된다.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [result, voice])

  const confess = useCallback(() => {
    if (!canConfess) return
    setShowConfessConfirm(false)
    setDidConfess(true)
    didConfessRef.current = true
    finishConversation(true)
  }, [canConfess, finishConversation])

  const onConfessTap = useCallback(() => {
    // 고백은 결과가 남는 일이라 계정이 필요하다.
    if (isGuest) setShowGuestConfess(true)
    else setShowConfessConfirm(true)
  }, [isGuest])

  /** 게스트는 **보내는 순간** 막는다 — 잠가 두면 무엇 때문에 못 쓰게 됐는지 모른 채 화면만 굳는다. */
  const send = useCallback(() => {
    if (!canSend) return
    if (isGuest && guestCallGate.exhausted(guestLimit)) {
      setGuestBlock({ kind: 'turns', limit: guestLimit })
      return
    }
    const text = input
    setInput('')
    if (isGuest) guestCallGate.spend()
    // 다시 듣던 소리는 새 턴과 겹치면 안 된다 — 회선은 turn.send 안의 stopSpeech 가 맡는다.
    replay.stop()
    void turn.send(text)
  }, [canSend, guestLimit, input, isGuest, replay, turn])

  /** 재도전 — 턴과 고백 기록을 비우고 새 통화 세션으로 처음부터 다시(오프닝도 다시). */
  const restart = useCallback(() => {
    nextStageGeneration.current += 1
    setNextStageAfterSuccess(null)
    callId.current = null
    resultRef.current = null
    finishing.current = false
    setIsFinishing(false)
    setCallError(null)
    setResult(null)
    setResultVideoUrl(null)
    setDidConfess(false)
    didConfessRef.current = false
    setWrappingUp(false)
    wrappingUpRef.current = false
    setInput('')
    turn.reset()
    openedOpening.current = false
    void voice.connect()
    void startCallSession()
  }, [startCallSession, turn, voice])

  /** 성공 — 다음 단계로 통화를 새로 건다(iOS onNextStage → beginConnecting). replace 라 히스토리 깊이가 보존된다. */
  const goNextStage = useCallback(() => {
    if (!nextStageAfterSuccess) return
    navigate(`/call/${characterId}/connecting?stage=${nextStageAfterSuccess.index}`, { replace: true })
  }, [characterId, navigate, nextStageAfterSuccess])

  /**
   * 통화 중에 세트를 갈아입는다 — iOS `changeStage`. 서버 카탈로그에 있고 열린 단계만.
   * **파일이 손에 들어온 뒤에 갈아 끼운다.** 이전 세트 배경 줄은 끊고, 새 세트 나머지는 뒤에서 한 줄로.
   */
  const changeStage = useCallback(
    (index: number) => {
      setShowWardrobe(false)
      if (index === activeIndex || !Number.isFinite(numericId)) return
      const option = wardrobe.find((item) => item.index === index)
      const next = wardrobeCatalog?.stage(index) ?? null
      if (!option || !(option.unlocked ?? false) || !next) return

      setLiveStage(next)
      callMediaCache.stopDraining()
      void (async () => {
        let loaded: CallClips
        try {
          loaded = await callApi.clips(numericId, index)
        } catch {
          return
        }
        const idles = (loaded.idle?.good ?? []).map((clip) => clip.url).filter(Boolean)
        // 못 받으면 3초에 포기하고 스트리밍으로라도 넘어간다 — 영영 안 바뀌는 것보다 낫다.
        if (idles[0]) await callMediaCache.localUrl(idles[0], 3000)
        setClips(loaded)
        setMood('good')
        setCacheGeneration((v) => v + 1)

        const rest = [
          ...(loaded.speaking ?? []).map((clip) => clip.url),
          ...idles.slice(1),
          ...(loaded.followup ?? []).map((clip) => clip.url),
        ].filter((url) => url && !callMediaCache.isCached(url))
        callMediaCache.startDraining(rest)
        const acts = await callApi.actions(numericId, index).catch(() => [] as CallAction[])
        setActions(acts)
        callMediaCache.prefetch(acts.map((action) => action.url))
      })()
    },
    [activeIndex, numericId, wardrobe, wardrobeCatalog],
  )

  const pickAction = useCallback(
    (action: CallAction) => {
      setShowActions(false)
      const id = window.setTimeout(() => turn.playActionClip(action.url), ACTION_PLAY_DELAY_MS)
      timers.current.push(id)
    },
    [turn],
  )

  const badgeText = stageBadgeText(activeStage, memberStage)

  /* ------------------------------ 렌더 ------------------------------ */

  return (
    <div className="videocall" data-theme="dark">
      <CallVideoStage
        posterUrl={posterUrl}
        idleUrls={idleUrls}
        overlayUrl={turn.overlay?.url ?? null}
        overlayPlaying={turn.overlay?.playing ?? false}
        overlayRate={turn.overlay?.rate ?? 1}
        muted
        onOverlayEnded={turn.handleOverlayEnded}
      />

      <div className="videocall__top-scrim" />

      <header className="videocall__header">
        <button
          type="button"
          className="videocall__round"
          aria-label="뒤로"
          onClick={() => {
            // 미션 통화는 나가면 이번 도전이 끝나므로 한 번 묻는다.
            // 여자친구 자유 통화는 도전권이 아니라 그냥 전화라서 확인 없이 바로 끊는다.
            if (result === null && isGirlfriend) leaveWithoutSettling()
            else if (result === null) setShowLeaveConfirm(true)
            else goBackFromCall()
          }}
        >
          <Icon name="chevron_left" size={16} bold />
        </button>

        <div className="spacer" />

        {/* 스테이지 표기는 오버레이로 화면 정중앙에 세운다 — 좌우 버튼 폭이 달라 spacer 로는 가운데가 아니었다(iOS bb517df). */}
        {isGirlfriend ? (
          <span className="videocall__name videocall__center truncate">{name}</span>
        ) : (
          <div className="videocall__mission videocall__center">
            <span className="videocall__mission-badge">{badgeText}</span>
            <span className={`videocall__turn-text${remainingTurns <= 3 ? ' is-warning' : ''}`}>
              {Math.min(usedTurns, maxTurns)}/{maxTurns}
            </span>
          </div>
        )}

        {!isGirlfriend && (
          <button
            type="button"
            className={`videocall__confess${canConfess ? ' is-on' : ''}${canConfess && turnsExhausted ? ' is-urgent' : ''}`}
            disabled={!canConfess}
            onClick={onConfessTap}
          >
            <Icon name="favorite" size={11} filled bold />
            고백하기
          </button>
        )}
      </header>

      <div className="videocall__bottom">
        {showSubtitle && (latest || pastCallMessages.length > 0) && (
          <div className="videocall__chatlog">
            {canExpandHistory && (
              <button
                type="button"
                className="videocall__chatlog-toggle"
                aria-label={historyExpanded ? '이번 턴 대화 접기' : '이번 턴 대화 펼치기'}
                onClick={() => setHistoryExpanded((value) => !value)}
              >
                <span>
                  <Icon name={historyExpanded ? 'keyboard_arrow_down' : 'keyboard_arrow_up'} size={9} bold />
                </span>
              </button>
            )}

            {historyExpanded && canExpandHistory ? (
              <div
                className="videocall__chatlog-scroll"
                ref={historyList}
                onScroll={(event) => {
                  const node = event.currentTarget
                  // 24px 는 손가락이 살짝 떨려도 붙어 있는 것으로 봐 주는 여유다.
                  setHistoryAtBottom(node.scrollTop + node.clientHeight >= node.scrollHeight - 24)
                }}
              >
                {expandedMessages.map((message) =>
                  message.kind === "divider" ? (
                    <div key={message.id} className="videocall__history-divider">
                      {message.text}
                    </div>
                  ) : (
                    <SubtitleBubble key={message.id} message={message} name={name} onTap={() => setHistoryExpanded(false)} />
                  ),
                )}
                {!historyAtBottom && (
                  <button
                    type="button"
                    className="videocall__chatlog-bottom"
                    aria-label="맨 아래로"
                    onClick={() => {
                      const node = historyList.current
                      if (node) node.scrollTo({ top: node.scrollHeight, behavior: 'smooth' })
                      setHistoryAtBottom(true)
                    }}
                  >
                    <Icon name="arrow_downward" size={11} bold />
                  </button>
                )}
              </div>
            ) : latest ? (
              // 말이 바뀔 때마다 갈아 끼운다. 밀려 올라가면 자막이 아니라 로그로 읽힌다.
              // 다시 듣기는 버블 **바깥**에 둔다 — 버블 자체가 펼치기 버튼이라 안에 넣으면 못 누른다.
              <div className="videocall__latest">
                <SubtitleBubble
                  key={latest.id}
                  message={latest}
                  name={name}
                  onTap={() => canExpandHistory && setHistoryExpanded(true)}
                />
                {latestReplay.source && (
                  <ReplayButton
                    active={latestReplay.active}
                    disabled={latestReplay.disabled}
                    onClick={() =>
                      latestReplay.active
                        ? replay.stop()
                        : latestReplay.source && replay.play(latest.turnKey, latestReplay.source)
                    }
                  />
                )}
              </div>
            ) : null}
          </div>
        )}

        {micOn && (
          <div className="videocall__speaking">
            <Icon name="graphic_eq" size={11} filled bold />
            말하는 중
          </div>
        )}

        <div className="videocall__input-row">
          <button
            type="button"
            className="videocall__round videocall__round--lg"
            aria-label={showSubtitle ? '자막 끄기' : '자막 켜기'}
            onClick={() => setShowSubtitle((value) => !value)}
          >
            <Icon name="closed_caption" size={16} filled={showSubtitle} bold />
          </button>
          <button
            type="button"
            className={`videocall__round videocall__round--lg${micOn ? ' is-on' : ''}`}
            aria-label={micOn ? '마이크 끄기' : '마이크 켜기'}
            onClick={() => setMicOn((value) => !value)}
          >
            <Icon name={micOn ? 'mic' : 'mic_off'} size={16} filled bold />
          </button>
          <button
            type="button"
            className={`videocall__round videocall__round--lg${speakerOn ? '' : ' is-off'}`}
            aria-label={speakerOn ? '스피커 끄기' : '스피커 켜기'}
            // 음소거만 — 회선·서버·다시 듣기는 건드리지 않는다(끊으면 되돌릴 수 없다).
            onClick={() => setSpeakerOn((value) => !value)}
          >
            <Icon name={speakerOn ? 'volume_up' : 'volume_off'} size={16} filled bold />
          </button>
          <button
            type="button"
            className={`videocall__round videocall__round--lg${turn.actionLoading ? ' is-loading' : ''}`}
            aria-label="행동"
            onClick={() => setShowActions(true)}
          >
            <Icon name="auto_fix_high" size={16} filled bold />
          </button>
          {showsWardrobeButton && (
            <button
              type="button"
              className="videocall__round videocall__round--lg"
              aria-label="갈아입기"
              onClick={() => setShowWardrobe(true)}
            >
              <Icon name="apparel" size={16} filled bold />
            </button>
          )}
          <button
            type="button"
            className="videocall__round videocall__round--lg"
            aria-label="대화 내용"
            onClick={() => setShowTranscript(true)}
          >
            <Icon name="chat" size={16} filled bold />
          </button>

          <textarea
            className="videocall__input"
            value={input}
            rows={1}
            disabled={turnsExhausted}
            placeholder={
              turnsExhausted
                ? `${maxTurns}턴을 모두 썼어요 · 고백만 남았어요`
                : turn.isOpening
                  ? '첫 마디를 듣는 중...'
                  : '메시지 입력...'
            }
            onChange={(event) => setInput(event.target.value)}
            onKeyDown={(event) => {
              if (event.key === 'Enter' && !event.shiftKey && !event.nativeEvent.isComposing) {
                event.preventDefault()
                send()
              }
            }}
          />

          <button type="button" className={`videocall__send${canSend ? ' is-on' : ''}`} aria-label="보내기" disabled={!canSend} onClick={send}>
            {turn.isSending ? <div className="spinner" /> : <Icon name="arrow_upward" size={14} bold />}
          </button>
        </div>
      </div>

      <CallActionSheet open={showActions} actions={actions} onClose={() => setShowActions(false)} onPick={pickAction} />

      <WardrobeSheet open={showWardrobe} stages={wardrobe} current={activeIndex} onClose={() => setShowWardrobe(false)} onPick={changeStage} />

      {/* 통화 중 나눈 대화 전체 (iOS transcriptSheet) */}
      <Sheet open={showTranscript} onClose={() => setShowTranscript(false)} detent="large" tone="dark">
        <div className="videocall__transcript">
          <div className="videocall__transcript-head">
            <h2>대화 내용</h2>
            <span>
              {usedTurns}/{maxTurns}턴
            </span>
          </div>
          <div className="videocall__transcript-list">
            {turn.messages.map((message) => {
              const { source, disabled, active } = replayFor(message)
              return (
                <div key={message.id} className="videocall__transcript-row">
                  <strong className={message.fromMe ? 'is-mine' : undefined}>
                    {message.fromMe ? '나' : name}
                    {source && (
                      <ReplayButton
                        active={active}
                        disabled={disabled}
                        onClick={() => (active ? replay.stop() : replay.play(message.turnKey, source))}
                      />
                    )}
                  </strong>
                  <span>{message.text}</span>
                </div>
              )
            })}
          </div>
        </div>
      </Sheet>

      <ConfirmDialog
        open={showConfessConfirm}
        title={`${name}에게 고백할까요?`}
        message="이번 통화에서 한 번만 시도할 수 있어요."
        actions={[
          { label: '고백하기', onClick: confess },
          { label: '아직이요', cancel: true, onClick: () => setShowConfessConfirm(false) },
        ]}
      />
      <ConfirmDialog
        open={showLeaveConfirm}
        title="통화를 끝낼까요?"
        message={'지금 나가면 이번 도전은 여기서 끝나고, 쓴 도전은 돌아오지 않아요.\n이어서 하려면 처음부터 다시 도전해야 해요.'}
        actions={[
          { label: '취소', cancel: true, onClick: () => setShowLeaveConfirm(false) },
          {
            label: '나가기',
            destructive: true,
            onClick: () => {
              setShowLeaveConfirm(false)
              leaveWithoutSettling()
            },
          },
        ]}
      />
      <ConfirmDialog
        open={showWrapUpConfirm}
        title={`${maxTurns}번의 대화를 모두 썼어요`}
        message={'이번 통화는 여기까지예요.\n결과를 보기 전에, 마지막으로 고백할 수도 있어요.'}
        actions={[
          { label: '잠깐만요', cancel: true, onClick: () => setShowWrapUpConfirm(false) },
          { label: '결과 보기', onClick: confirmWrapUp },
        ]}
      />
      <ConfirmDialog
        open={showGuestConfess}
        title="로그인하고 고백할까요?"
        message={'고백은 결과가 남는 일이라 계정이 필요해요.\n로그인하면 지금 이 자리에서 이어서 할 수 있어요.'}
        actions={[
          {
            label: '로그인하러 가기',
            onClick: () => {
              useAuthStore.getState().signOut()
              navigate('/login', { replace: true })
            },
          },
          { label: '나중에', cancel: true, onClick: () => setShowGuestConfess(false) },
        ]}
      />

      {/* 턴을 다 쓴 뒤 결과가 나오기까지를 덮는 화면 (iOS wrapUpScreen) */}
      {wrappingUp && result === null && (
        <div className="videocall__wrapup">
          <h2>대화가 끝났어요</h2>
          <p>{`${name} 님과의 ${maxTurns}턴을 모두 썼어요.\n마음이 어떻게 움직였는지 확인하러 가요.`}</p>
          <div className="spinner" />
          <span className="videocall__wrapup-note">결과를 정리하는 중…</span>
          <button
            type="button"
            className="videocall__wrapup-later"
            onClick={() => {
              setWrappingUp(false)
              leaveWithoutSettling()
            }}
          >
            나중에 보기
          </button>
        </div>
      )}

      {/* 게스트가 체험 분량을 다 썼을 때 (iOS guestWall) */}
      {guestBlock && (
        <GuestGate
          variant="wall"
          title={guestBlock.kind === 'calls' ? '체험 통화를 모두 썼어요' : '여기까지가 체험이에요'}
          body={
            guestBlock.kind === 'calls'
              ? `게스트는 ${guestBlock.limit}번까지 통화할 수 있어요.\n로그인하면 이어서 대화할 수 있어요.`
              : '로그인하면 이어서 대화하고 고백할 수 있어요.'
          }
          secondary={{
            label: '돌아가기',
            onClick: () => {
              setGuestBlock(null)
              leaveWithoutSettling()
            },
          }}
        />
      )}

      {result !== null && (
        <CallResultView
          outcome={result}
          videoUrl={resultVideoUrl}
          characterName={name}
          stage={memberStage ?? 0}
          nextStageName={nextStageAfterSuccess?.name ?? null}
          onRetry={restart}
          onNextStage={goNextStage}
          onProfile={() => navigate(`/characters/${characterId}`)}
          onClose={() => goBackFromCall()}
        />
      )}

      {turn.errorMessage && !callError && (
        <div className="videocall__error" role="alert">
          <span>{turn.errorMessage}</span>
          <button type="button" onClick={turn.clearError}>
            확인
          </button>
        </div>
      )}

      {/* 다시 듣기 실패는 통화 자체와 무관하다 — 통화 오류가 떠 있으면 그쪽이 먼저다. */}
      {replay.error && !turn.errorMessage && !callError && (
        <div className="videocall__error" role="alert">
          <span>{replay.error}</span>
          <button type="button" onClick={replay.stop}>
            확인
          </button>
        </div>
      )}

      {callError && (
        <div className="videocall__error" role="alert">
          <span>
            {callError === 'start'
              ? '통화를 시작하지 못했어요. 다시 시도해 주세요.'
              : '결과 저장에 실패했어요. 다시 시도하면 같은 통화를 안전하게 정산해요.'}
          </span>
          {/* 시작 실패에는 "나가기"도 준다 — 재시도만 있으면 갇힌다(iOS callRecovery == .start). */}
          {callError === 'start' && (
            <button type="button" onClick={() => goBackFromCall()}>
              나가기
            </button>
          )}
          <button
            type="button"
            onClick={() => {
              if (callError === 'start') {
                setCallError(null)
                void startCallSession().then((ok) => {
                  if (ok) {
                    openedOpening.current = false
                  }
                })
              } else {
                finishConversation(didConfessRef.current)
              }
            }}
          >
            다시 시도
          </button>
        </div>
      )}
    </div>
  )
}

/**
 * 다시 듣기 — 이 턴의 소리를 회선 밖에서 다시 튼다. 재생 중이면 같은 자리가 중지 버튼이다.
 * 자막 버블 안에 넣지 않는다(버블이 이미 버튼이다).
 */
function ReplayButton({ active, disabled, onClick }: { active: boolean; disabled: boolean; onClick: () => void }) {
  return (
    <button
      type="button"
      className={`videocall__replay${active ? ' is-active' : ''}`}
      aria-label={active ? '재생 중지' : '다시 듣기'}
      disabled={disabled}
      onClick={onClick}
    >
      <Icon name={active ? 'stop_circle' : 'replay'} size={14} bold />
    </button>
  )
}

/** 자막 버블 — 이름(위) + 본문(아래, 4줄 한계). 자막을 눌러도 화살표와 같은 일을 한다. */
function SubtitleBubble({ message, name, onTap }: { message: CallMessage; name: string; onTap: () => void }) {
  return (
    <button type="button" className="videocall__bubble" onClick={onTap}>
      <span className={`videocall__bubble-who${message.fromMe ? ' is-mine' : ''}`}>{message.fromMe ? '나' : name}</span>
      <span className="videocall__bubble-text">
        <span>{message.text}</span>
      </span>
    </button>
  )
}


const PAST_CALL_DIVIDER_ID = -3

/** call_id 있는 행만 통화 이력으로 옮긴다. 사진은 빼고, 시작/끝 마커는 구분선으로 둔다.
 *  제외는 이번 통화 id 로만 한다. abandon 은 call_end 를 안 남기므로 열린 통화를 추정하면
 *  직전 통화가 통째로 빠진다. 종료 마커가 없어도 다음 "통화 시작"으로 경계가 보인다. */
function mapPastCallMessages(rows: ConversationMessage[], excludingCallID: number): CallMessage[] {
  let nextID = -100
  const mapped: CallMessage[] = []
  for (const row of rows) {
    if (row.call_id == null || row.call_id === excludingCallID) continue
    if (row.message_type === "photo" || row.photo) continue

    if (row.message_type === "call_start" || row.message_type === "call_end") {
      mapped.push({ id: nextID, fromMe: false, text: markerText(row), kind: "divider", turnKey: -1 })
      nextID -= 1
      continue
    }

    const content = row.content?.trim()
    if (!content) continue
    const fromMe = row.role === "member" || row.role === "user"
    mapped.push({ id: nextID, fromMe, text: content, kind: "call", turnKey: -1 })
    nextID -= 1
  }
  return mapped
}

function markerText(row: ConversationMessage): string {
  const label = row.message_type === "call_end" ? "통화 종료" : "통화 시작"
  if (!row.created_at) return label
  const date = new Date(row.created_at)
  if (Number.isNaN(date.getTime())) return label
  const hh = String(date.getHours()).padStart(2, "0")
  const mm = String(date.getMinutes()).padStart(2, "0")
  return hh + ":" + mm + " " + label
}

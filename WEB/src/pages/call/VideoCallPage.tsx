import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { useBeforeUnload, useBlocker, useNavigate, useParams, useSearchParams } from 'react-router-dom'
import { ConfirmDialog } from '../../components/ConfirmDialog'
import { GuestGate } from '../../components/GuestGate'
import { Icon } from '../../components/Icon'
import { CallReplySuggestions } from '../../call/CallReplySuggestions'
import { CallActionSheet } from '../../call/CallActionSheet'
import { CallResultView, type CallOutcome } from '../../call/CallResultView'
import { WardrobeSheet } from '../../call/WardrobeSheet'
import { CallVideoStage } from '../../call/media/CallVideoStage'
import { callMediaCache } from '../../call/media/callMediaCache'
import { RtcVoiceSession } from '../../call/rtc/rtcVoiceSession'
import { SpeechActivity } from '../../call/rtc/speechActivity'
import { VOICE_GATE_DEFAULT_CONFIG, VoiceGate } from '../../call/rtc/voiceGate'
import { isOverlappingBackchannel } from '../../call/rtc/transcriptReview'
import { parseVoiceGateConfig } from '../../domain/remoteConfigValues'
import { peekAudioContext } from '../../call/rtc/audioContext'
import { AffinityMeter } from '../../call/AffinityMeter'
import { PROVISIONAL_SUBTITLE_ID, useCallTurn, type CallMessage } from '../../call/useCallTurn'
import { useVoiceReplay } from '../../call/useVoiceReplay'
import { voiceSessionHandoff } from '../../call/voiceSessionHandoff'
import { callApi } from '../../api/callApi'
import { memberApi } from '../../api/memberApi'
import { RechargeSheet } from '../my/RechargeSheet'
import { PAYMENTS_ENABLED } from '../../config/constants'
import {
  BILLING_TICK_RETRY_MS,
  GIRLFRIEND_PER_MINUTE_KEY,
  creditShortageOf,
  nextTickDelay,
  parseCallBilling,
  type CallBilling,
  type CreditShortage,
} from '../../domain/callCredit'
import { callLanguageTarget, voiceLanguageUnavailableOf, type VoiceLanguageUnavailable } from '../../domain/callVoiceLanguage'
import {
  GIRLFRIEND_LOCK_MESSAGE,
  GIRLFRIEND_LOCK_TITLE,
  GIRLFRIEND_REQUIRED,
  GIRLFRIEND_REQUIRED_CODE,
} from '../../domain/callActionAccess'
import { characterApi } from '../../api/characterApi'
import { conversationApi } from '../../api/conversationApi'
import { ApiError } from '../../api/client'
import type { CallAction, CallClips, CallSessionAffinity, CallStageOption, ConversationMessage } from '../../api/types'
import type { StreamAffinity } from '../../domain/conversationTurnState'
import { playableIdlePool } from '../../call/idlePool'
import { TURN_WRAPUP_PROMPT_DELAY_MS } from '../../config/constants'
import type { CallStage } from '../../domain/callStage'
import { buildCallStageCatalog, type CallStageCatalog } from '../../domain/callStageCatalog'
import { guestTurnLimit, stageBadgeText, turnLimit } from '../../domain/callMission'
import { guestCallGate } from '../../domain/guestGates'
import { pickFallbackClip } from '../../domain/fallbackClip'
import {
  DAILY_FREE_UNLOCK_LIMIT_MESSAGE,
  DAILY_FREE_UNLOCK_LIMIT_TITLE,
  DAILY_REPLY_LIMIT_MESSAGE,
  isFreeUnlock,
  webLimitOf,
} from '../../domain/webDailyLimit'
import { useAuthStore } from '../../stores/authStore'
import { useAudienceStore } from '../../stores/audienceStore'
import { remoteConfig, useCallVideoRate, useGirlfriendStage, usePrice } from '../../stores/remoteConfigStore'
import { useStageStore } from '../../stores/stageStore'
import { useLocale } from '../../i18n/LocaleProvider'
import type { AppLocale } from '../../i18n/locale'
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
 *  ## 나가기와 이어하기 (api-svc 3ba5ad4)
 *  스테이지 도전에서 판이 끝나는 길은 둘뿐이다 — **고백**(`end`, 정산)과 **"통화 종료"로 직접 끊기**
 *  (`abandon`, 확인창을 한 번 거친다). 그 밖의 이탈(뒤로가기 버튼·브라우저 뒤로가기·새로고침·탭 닫기·
 *  본인인증/충전으로 잠깐 나가기)은 `leave` 만 알리고 판을 열어 둔다. 다시 들어오면 서버가 같은 통화를
 *  `resumed: true` 로 돌려주고, 화면은 첫 마디를 건너뛴 채 `GET /calls/{id}` 의 전사·남은 턴을 깔고
 *  입력부터 잇는다. 라우터 blocker 가 화면 버튼뿐 아니라 브라우저 뒤로가기(POP)도 같은 길로 모은다.
 *
 *  여자친구 자유 통화는 미션이 아니라 예전처럼 어떤 이탈이든 `abandon` 으로 닫는다.
 */
type GuestBlock = { kind: 'calls'; limit: number } | { kind: 'turns'; limit: number }

/** 서버 스냅샷의 호감도를 턴 스트림이 주는 모양으로 옮긴다. */
function restoredAffinity(affinity: CallSessionAffinity | null | undefined): StreamAffinity | null {
  if (!affinity) return null
  return {
    score: affinity.score,
    target: affinity.target,
    rulesVersion: null,
    lastTurn: affinity.last_turn_no == null
      ? null
      : { turnNo: affinity.last_turn_no, turnTotal: affinity.last_turn_total ?? 0, topCategory: affinity.top_category },
  }
}

export default function VideoCallPage() {
  const { locale, setLocale, t } = useLocale()
  const { characterId = '' } = useParams()
  const [searchParams] = useSearchParams()
  const navigate = useNavigate()
  const callViewport = useRef<HTMLDivElement>(null)
  useEffect(() => {
    const viewport = window.visualViewport
    if (!viewport) return
    const update = () => {
      // Keep native-sized controls above the mobile keyboard without changing desktop layout.
      if (viewport.scale !== 1) return
      callViewport.current?.style.setProperty('--call-visible-height', `${viewport.height}px`)
      callViewport.current?.style.setProperty('--call-visible-top', `${viewport.offsetTop}px`)
    }
    update()
    viewport.addEventListener('resize', update)
    viewport.addEventListener('scroll', update)
    return () => { viewport.removeEventListener('resize', update); viewport.removeEventListener('scroll', update) }
  }, [])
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
  const girlfriendStage = useGirlfriendStage()
  const isGirlfriend = memberStage === girlfriendStage
  const isGuest = useAuthStore((state) => state.status === 'guest')

  /* --------------------------- 실시간 층 --------------------------- */

  // 연결 화면이 열어 둔 회선을 이어받는다. key 로 페이지가 리마운트되므로 통화마다 새것이다.
  const voice = useMemo(
    () => (handoffKey ? voiceSessionHandoff.claim(handoffKey) : null) ?? new RtcVoiceSession(),
    [handoffKey],
  )
  const speech = useMemo(() => new SpeechActivity(), [])
  const gate = useMemo(
    () =>
      new VoiceGate(
        () => voice.microphoneAnalyserNode,
        () => speech.isSpeaking,
        // 발화 판정값은 원격 설정 `voice.gate.web`(앱의 `voice.gate` 와 따로 둔다) — 통화 시작 시점 값으로 고정한다.
        parseVoiceGateConfig(remoteConfig.string('voice.gate.web'), VOICE_GATE_DEFAULT_CONFIG),
      ),
    [speech, voice],
  )

  const [isConnected, setIsConnected] = useState(false)
  const [micMuted, setMicMuted] = useState(false)
  const [isDictating, setIsDictating] = useState(false)
  const [partialTranscript, setPartialTranscript] = useState('')
  const [micError, setMicError] = useState<string | null>(null)
  const [showMicHelp, setShowMicHelp] = useState(false)
  /**
   * 마이크 권한을 다시 묻는다. 얻으면 마이크를 켠 상태로 두고, 브라우저가 차단으로 기억해
   * 창조차 뜨지 않으면 사이트 설정에서 허용하는 법을 안내한다.
   */
  const enableMicrophone = async () => {
    const ok = await voice.retryMicrophone()
    if (ok) {
      setMicError(null)
      setMicMuted(false)
      gate.setMuted(false)
    } else {
      setShowMicHelp(true)
    }
  }
  const [speakerOn, setSpeakerOn] = useState(true)

  useEffect(() => {
    voice.setSpeakerEnabled(speakerOn)
  }, [speakerOn, voice])

  /* ------------------------------ 상태 ------------------------------ */

  const [name, setName] = useState('')
  const [profilePhotoUrl, setProfilePhotoUrl] = useState<string | null>(null)
  const [clips, setClips] = useState<CallClips | null>(null)
  const [actions, setActions] = useState<CallAction[]>([])
  const [mood, setMood] = useState('good')
  const [cacheGeneration, setCacheGeneration] = useState(0)
  const [showSubtitle, setShowSubtitle] = useState(true)
  const [showActions, setShowActions] = useState(false)
  const [pendingActionPurchase, setPendingActionPurchase] = useState<CallAction | null>(null)
  const [showActionIdentityPrompt, setShowActionIdentityPrompt] = useState(false)
  const [actionNotice, setActionNotice] = useState<{ title: string; message: string; recharge?: boolean } | null>(null)
  const [purchasingAction, setPurchasingAction] = useState(false)
  const [showTranscript, setShowTranscript] = useState(false)
  const [historyAtBottom, setHistoryAtBottom] = useState(true)
  const [pastCallMessages, setPastCallMessages] = useState<CallMessage[]>([])
  const [input, setInput] = useState('')
  const inputElement = useRef<HTMLTextAreaElement>(null)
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
  const [completedStage, setCompletedStage] = useState<number | null>(null)
  /**
   * 이어하기로 돌아온 판이 이미 발화를 더 받을 수 없다(남은 턴 0·정산 중·자동 정산 끝).
   * 로컬 턴 한도(`maxTurns`, 원격 설정)와 서버 run 한도가 어긋나도 서버 쪽을 따른다.
   */
  const [runClosed, setRunClosed] = useState(false)
  /**
   * 오늘 나눌 수 있는 대화를 다 썼다(웹 하루 한도, 429 DAILY_REPLY_LIMIT_REACHED).
   * 입력을 닫고 안내를 띄운 뒤 "통화 종료"로 나간다 — 판은 열어 두므로 내일 이어진다.
   */
  const [dailyReplyLimitReached, setDailyReplyLimitReached] = useState(false)
  /** 통화 시작이 크레딧 부족으로 거절됐다(402 INSUFFICIENT_CREDIT) — 필요·보유 크레딧. */
  const [creditShort, setCreditShort] = useState<CreditShortage | null>(null)
  /**
   * 이 캐릭터에게 지금 언어의 목소리가 없다(409 VOICE_LANGUAGE_NOT_AVAILABLE). 다시 시도로는 안 풀린다 —
   * 목소리가 있는 언어로 바꾸고 다시 걸게 한다(Android b2b2e51).
   */
  const [voiceLanguageBlock, setVoiceLanguageBlock] = useState<VoiceLanguageUnavailable | null>(null)
  const [switchingCallLanguage, setSwitchingCallLanguage] = useState(false)
  /**
   * 여자친구 통화 중 크레딧이 떨어졌다(tick·턴·첫 마디의 402). 마이크·목소리·입력·응답을 모두 멈추고
   * 충전 막을 띄운다. 충전 뒤 tick 이 200 이면 걷고 같은 통화를 잇는다.
   */
  const [creditExhausted, setCreditExhausted] = useState(false)
  const creditExhaustedRef = useRef(false)
  const [creditResume, setCreditResume] = useState<'idle' | 'checking' | 'short' | 'failed'>('idle')
  /** 서버가 이 통화에 매긴 분당 가격. 0 이면 분 단위 과금이 없는 통화다(스테이지 도전·웹 무료 등). */
  const [billedPerMinute, setBilledPerMinute] = useState(0)
  /** 통화 화면 위에서 여는 충전 시트 — 무엇 때문에 열었는지에 따라 충전 뒤 할 일이 다르다. */
  const [rechargeFor, setRechargeFor] = useState<'start' | 'exhausted' | 'action' | null>(null)
  const [rechargeBalance, setRechargeBalance] = useState(0)
  /** 특별행동 시트 전체 잠금(응답 `locked_reason`, 여자친구 전이면 "girlfriend_required"). */
  const [actionsLockedReason, setActionsLockedReason] = useState<string | null>(null)
  // 안내 문구의 가격은 원격 설정 값(price.girlfriend_call_per_minute), 없으면 서버가 준 값.
  const configuredPerMinute = usePrice(GIRLFRIEND_PER_MINUTE_KEY)
  const perMinuteLabel = configuredPerMinute > 0 ? configuredPerMinute : billedPerMinute

  /** 통화 중에 갈아입은 단계. null 이면 아직 시작값 그대로다. */
  const [liveStage, setLiveStage] = useState<CallStage | null>(null)
  const [wardrobe, setWardrobe] = useState<CallStageOption[]>([])
  const [wardrobeCatalog, setWardrobeCatalog] = useState<CallStageCatalog | null>(null)
  const [showWardrobe, setShowWardrobe] = useState(false)

  const activeStage: CallStage | null = useMemo(() => {
    if (liveStage) return liveStage
    if (stageIndex === null) return null
    return wardrobeCatalog?.stage(stageIndex) ?? { index: stageIndex, name: locale === 'ko-KR' ? `스테이지 ${stageIndex}` : locale === 'ja-JP' ? `ステージ ${stageIndex}` : locale === 'hi-IN' ? `स्टेज ${stageIndex}` : locale === 'es-ES' ? `Etapa ${stageIndex}` : `Stage ${stageIndex}`, isUnlocked: true, isCleared: false, isPlayable: true }
  }, [liveStage, locale, stageIndex, wardrobeCatalog])
  const activeIndex = activeStage?.index ?? stageIndex
  const idleRate = useCallVideoRate(numericId, activeIndex)

  const callId = useRef<number | null>(null)
  const startingCall = useRef(false)
  const timers = useRef<number[]>([])
  const finishing = useRef(false)
  const resultRef = useRef<CallOutcome | null>(null)
  const didConfessRef = useRef(false)
  const wrappingUpRef = useRef(false)
  const usedTurnsRef = useRef(0)
  const finishRef = useRef<(guess: boolean) => void>(() => {})
  const restartRef = useRef<() => void>(() => {})
  const restoreCallRef = useRef<(id: number) => Promise<void>>(async () => {})
  const historyList = useRef<HTMLDivElement | null>(null)
  const transcriptToggle = useRef<HTMLButtonElement>(null)
  const openedOpening = useRef(false)
  const inputRef = useRef('')
  const dictatingRef = useRef(false)
  const speechOverlappedCharacterRef = useRef(false)
  const pendingSpeechSegmentsRef = useRef<{ overlappedCharacter: boolean; longEnough: boolean }[]>([])
  /** 말은 끝났는데 아직 보낼 수 없는 차례(첫 마디·앞 턴 처리 중)에 들은 말. 보낼 수 있게 되면 바로 보낸다. */
  const pendingVoiceRef = useRef('')
  const allowNavigation = useRef(false)
  const isGirlfriendRef = useRef(isGirlfriend)
  useEffect(() => {
    isGirlfriendRef.current = isGirlfriend
  }, [isGirlfriend])

  const blocker = useBlocker(
    useCallback(
      ({ currentLocation, nextLocation }) =>
        !allowNavigation.current &&
        result === null &&
        (`${currentLocation.pathname}${currentLocation.search}` !==
          `${nextLocation.pathname}${nextLocation.search}`),
      [result],
    ),
  )

  // SPA 경로 이동은 blocker가 맡고, 문서 자체가 사라지는 새로고침·탭 닫기는 브라우저 경고를 쓴다.
  // 스테이지 도전은 묻지 않는다 — 새로고침해도 같은 판으로 돌아온다(이탈은 pagehide 의 leave).
  useBeforeUnload(
    useCallback((event) => {
      if (resultRef.current !== null || callId.current === null || !isGirlfriendRef.current) return
      event.preventDefault()
      event.returnValue = ''
    }, []),
    { capture: true },
  )

  const maxTurns = turnLimit(remoteConfig.int)
  const guestLimit = guestTurnLimit(remoteConfig.int)

  /**
   * 정산 없이 판을 닫고 나간다 — "통화 종료"로 직접 끊은 경우(iOS leaveWithoutSettling).
   * 결과 화면을 본 뒤의 나가기(result !== null)는 이미 정산된 판이라 그냥 `goBackFromCall`.
   */
  const leaveWithoutSettling = useCallback(() => {
    if (callId.current !== null) callApi.abandon(callId.current)
    if (blocker.state === 'blocked') {
      blocker.proceed()
      return
    }
    allowNavigation.current = true
    goBackFromCall()
  }, [blocker, goBackFromCall])

  /**
   * 판을 열어 둔 채 나간다 — 다음 진입이 같은 판으로 이어진다(`leave`). 묻지 않는다: 잃는 것이 없다.
   * 여자친구 자유 통화는 이어하기 대상이 아니라 예전대로 닫는다.
   */
  const leaveForLater = useCallback(() => {
    if (isGirlfriend) {
      leaveWithoutSettling()
      return
    }
    if (callId.current !== null) callApi.leave(callId.current)
    if (blocker.state === 'blocked') {
      blocker.proceed()
      return
    }
    allowNavigation.current = true
    goBackFromCall()
  }, [blocker, goBackFromCall, isGirlfriend, leaveWithoutSettling])

  const leaveForLogin = useCallback(() => {
    if (callId.current !== null) callApi.abandon(callId.current)
    allowNavigation.current = true
    useAuthStore.getState().signOut()
    navigate('/login', {
      replace: true,
      state: { from: `/call/${characterId}/stage` },
    })
  }, [characterId, navigate])

  // 브라우저 뒤로가기·다른 화면으로의 이동은 "그냥 나가기"다 — 판을 닫지 않는다.
  useEffect(() => {
    if (blocker.state !== 'blocked') return
    leaveForLater()
  }, [blocker.state, leaveForLater])

  useEffect(() => {
    resultRef.current = result
  }, [result])
  useEffect(() => {
    wrappingUpRef.current = wrappingUp
  }, [wrappingUp])
  useEffect(() => {
    inputRef.current = input
  }, [input])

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
   * 마지막 턴의 답까지 **듣고 나면** 고백을 요청한다 — iOS `finishIfTurnsExhausted`.
   * 마지막 대사를 읽을 시간은 5초로 보장하고, 턴을 모두 쓴 뒤에는 대기 선택지를 두지 않는다.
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

  /** 마지막 고백 — 정산 대기 덮개 → 고백 판정 API. */
  const confirmWrapUp = useCallback(() => {
    setShowWrapUpConfirm(false)
    setDidConfess(true)
    didConfessRef.current = true
    setWrappingUp(true)
    wrappingUpRef.current = true
    finishRef.current(true)
  }, [])

  const turn = useCallTurn({
    characterId: numericId,
    stage: activeIndex,
    voice,
    speech,
    speakerEnabled: speakerOn,
    onMoodChange,
    onReplyLanded,
    awaitAffinity: !isGirlfriend,
    loadAffinity: useCallback(async (signal: AbortSignal) => {
      const id = callId.current
      if (id === null) return null
      const detail = await callApi.detail(id, signal)
      return restoredAffinity(detail.session?.affinity)
    }, []),
    // 새 통화인데 서버가 지난 판의 run 을 물려받은 경우(열린 run 재사용) — 서버 전사로 맞춘다.
    onOpeningAlreadyPlayed: useCallback(() => {
      if (callId.current !== null) void restoreCallRef.current(callId.current)
    }, []),
    // 하루 대화 한도 — 오류 줄 대신 안내를 띄우고 통화를 접는다. 줄 세운 음성도 버린다.
    onDailyReplyLimit: useCallback(() => {
      pendingVoiceRef.current = ''
      setShowWrapUpConfirm(false)
      setDailyReplyLimitReached(true)
    }, []),
    // 크레딧 소진(402) — 접수되지 않은 내 말은 입력칸에 돌려놓고(비어 있을 때만) 충전 막을 띄운다.
    onInsufficientCredit: useCallback((rejected: string | null) => {
      if (rejected && !inputRef.current.trim()) {
        inputRef.current = rejected
        setInput(rejected)
      }
      enterCreditExhaustedRef.current()
    }, []),
    // 서버가 감정 클립을 못 고른 턴에도 한 편은 튼다 — 지금 단계 세트·대기 무드 기준.
    pickFallbackClip: useCallback(
      (avoidKey: string | null) => pickFallbackClip(clips, { mood, avoidKey }),
      [clips, mood],
    ),
  })

  const replay = useVoiceReplay({ characterId: numericId, speech })

  /* --------------------------- 분 단위 과금 --------------------------- */

  /**
   * 여자친구 통화는 1분씩 앞으로 산다(2026-10-21 계약). 이용권 끝(`billed_until`) 5초 전에 tick 을 불러
   * 다음 1분을 사고, 응답의 billed_until 로 다음을 예약한다. 402 가 아닌 실패는 15초마다 다시 부른다.
   * 화면을 떠나면 타이머도 사라진다 — 떠나 있는 동안은 사지 않는다.
   */
  const tickTimer = useRef<number | null>(null)
  const billingRef = useRef<CallBilling | null>(null)
  const enterCreditExhaustedRef = useRef<() => void>(() => {})
  const runBillingTickRef = useRef<() => Promise<'ok' | 'short' | 'failed'>>(async () => 'failed')
  const clearBillingTick = useCallback(() => {
    if (tickTimer.current !== null) window.clearTimeout(tickTimer.current)
    tickTimer.current = null
  }, [])
  const scheduleBillingTick = useCallback((delay: number) => {
    clearBillingTick()
    tickTimer.current = window.setTimeout(() => {
      tickTimer.current = null
      void runBillingTickRef.current()
    }, delay)
  }, [clearBillingTick])
  const applyBilling = useCallback((billing: CallBilling | null) => {
    billingRef.current = billing
    setBilledPerMinute(billing?.perMinute ?? 0)
    clearBillingTick()
    const delay = nextTickDelay(billing, Date.now())
    if (delay === null || creditExhaustedRef.current) return
    scheduleBillingTick(delay)
  }, [clearBillingTick, scheduleBillingTick])
  const runBillingTick = useCallback(async (): Promise<'ok' | 'short' | 'failed'> => {
    const id = callId.current
    if (id === null || resultRef.current !== null) return 'failed'
    try {
      const response = await callApi.tick(id)
      if (callId.current !== id) return 'failed'
      applyBilling(parseCallBilling(response))
      return 'ok'
    } catch (error) {
      if (callId.current !== id) return 'failed'
      if (creditShortageOf(error)) {
        enterCreditExhaustedRef.current()
        return 'short'
      }
      if (!creditExhaustedRef.current) scheduleBillingTick(BILLING_TICK_RETRY_MS)
      return 'failed'
    }
  }, [applyBilling, scheduleBillingTick])
  useEffect(() => {
    runBillingTickRef.current = runBillingTick
  }, [runBillingTick])
  useEffect(() => clearBillingTick, [clearBillingTick])

  /** 크레딧이 소진되기 직전의 마이크 상태. 충전 뒤 그대로 되돌린다. */
  const micMutedBeforeCreditOut = useRef(false)
  const haltTurn = turn.halt
  /** "크레딧 소진" — 듣기·말하기·응답을 모두 멈추고 충전 막을 띄운다. */
  const enterCreditExhausted = useCallback(() => {
    if (resultRef.current !== null) return
    clearBillingTick()
    if (creditExhaustedRef.current) return
    creditExhaustedRef.current = true
    setCreditExhausted(true)
    setCreditResume('idle')
    pendingVoiceRef.current = ''
    pendingSpeechSegmentsRef.current = []
    setPartialTranscript('')
    if (dictatingRef.current) {
      dictatingRef.current = false
      setIsDictating(false)
      voice.setDictating(false)
    }
    setMicMuted((current) => {
      micMutedBeforeCreditOut.current = current
      return true
    })
    gate.setMuted(true)
    haltTurn()
    replay.stop()
    setShowActions(false)
    setShowWardrobe(false)
  }, [clearBillingTick, gate, haltTurn, replay, voice])
  useEffect(() => {
    enterCreditExhaustedRef.current = enterCreditExhausted
  }, [enterCreditExhausted])

  useEffect(() => {
    usedTurnsRef.current = turn.usedTurns
  }, [turn.usedTurns])

  /* ------------------------------ 세션 ------------------------------ */

  /**
   * 이어하기 — `GET /calls/{id}` 의 run 전사와 남은 턴으로 화면을 되살린다.
   * 전사를 못 받아도(chat-svc 일시 장애면 session 이 null) 통화는 이어진다 — 입력부터 받는다.
   * run 이 더 받을 수 없으면(남은 턴 0·RESOLVING·자동 정산 끝) 입력을 닫고 고백(정산)만 남긴다.
   */
  const restoreTurns = turn.restore
  const restoreCall = useCallback(async (id: number) => {
    let detail
    try {
      detail = await callApi.detail(id)
    } catch {
      return
    }
    const session = detail.session
    if (!session) return
    restoreTurns(
      session.messages.map((message) => ({
        fromMe: message.role === 'user',
        text: message.text,
        turnNo: message.turn_no,
      })),
      restoredAffinity(session.affinity),
    )
    if (session.turns_remaining === 0 || session.run_status !== 'ACTIVE') setRunClosed(true)
  }, [restoreTurns])
  useEffect(() => {
    restoreCallRef.current = restoreCall
  }, [restoreCall])

  /** 서버 통화 행을 만든 뒤에만 메시지와 고백을 허용한다. 성공하면 첫 마디를 요청한다. */
  const startCallSession = useCallback(async () => {
    if (startingCall.current || callId.current !== null) return
    startingCall.current = true
    setCallState('starting')
    setCallError(null)
    setCreditShort(null)
    try {
      const session = await callApi.start(numericId)
      callId.current = session.call_id
      // 여자친구 통화면 첫 1분은 시작할 때 냈다 — 끝나기 5초 전에 다음 1분을 사러 간다.
      applyBilling(parseCallBilling(session.billing))
      if (session.resumed) {
        // 나갔던 판으로 돌아왔다. 첫 마디는 이미 들었고(서버도 409 로 막는다) 지난 대화는
        // 서버 전사가 정본이다 — 그걸 깔고 남은 턴부터 잇는다.
        openedOpening.current = true
        await restoreCall(session.call_id)
      }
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
      // 크레딧이 모자라 통화를 만들지 않았다(402) — 일반 실패 대신 필요 크레딧과 충전을 안내한다.
      const shortage = creditShortageOf(error)
      if (shortage) {
        setCreditShort(shortage)
        setCallState('error')
        return false
      }
      const voiceLanguage = voiceLanguageUnavailableOf(error)
      if (voiceLanguage) {
        setVoiceLanguageBlock(voiceLanguage)
        setCallState('error')
        return false
      }
      setCallState('error')
      setCallError('start')
      return false
    } finally {
      startingCall.current = false
    }
  }, [applyBilling, numericId, restoreCall])

  /* ------------------------------ 마운트 ------------------------------ */

  useEffect(() => {
    voice.onMicrophoneError = setMicError
    setMicError(voice.microphoneError)
    const dispose = voice.subscribe((state) => {
      setIsConnected(state === 'connected')
      if (state === 'connected') setMicError(voice.microphoneError)
    })
    return () => {
      dispose()
      voice.onMicrophoneError = null
    }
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
    const profile = characterApi.profile(numericId, controller.signal)
    void profile
      .then((detail) => {
        setName(detail.name ?? '')
        // 캐릭터가 말하는 언어 = 사용자가 답할 언어. 받아쓰기를 이 언어로 고정한다(자동 감지 오인식).
        voice.setAsrLanguage(detail.content_locale ?? null)
        setProfilePhotoUrl(detail.profile_photo_url)
        setWardrobe(detail.stages ?? [])
        try {
          setWardrobeCatalog(buildCallStageCatalog(detail))
        } catch {
          setWardrobeCatalog(null)
        }
      })
      .catch(() => {})

    // 앞 화면에서 고른 단계의 세트. 연결 화면이 이미 앞부분을 받아 두었다 — 남은 것만 배경 줄로.
    // 연결 화면이 마감 안에 못 받고 넘긴 것 **뒤에** 붙인다(appendDraining). 갈아 끼우면 그것들이 버려진다.
    void callApi
      .clips(numericId, stageIndex, controller.signal)
      .then(async (loaded) => {
        setClips(loaded)
        const idle = loaded.idle?.good ?? Object.values(loaded.idle ?? {}).flat()
        // 감정 카탈로그는 수십 편이다. 전부 받지 않고 화면이 반복 재생할 idle만 예열한다.
        // 실제 감정·말하기 클립은 서버 선택 결과를 받은 뒤 useCallTurn.fetchNow가 한 편만 받는다.
        const background = idle
          .map((clip) => clip.url)
          .filter((url) => url && !callMediaCache.isCached(url))
        callMediaCache.appendDraining(background)
        if (!isGirlfriend) return

        // 여자친구는 통화 중에 단계(옷)를 갈아입는다. 고른 단계 다음에 **열린 다른 단계**의 대기 영상을
        // 잇는다 — 단계마다 한 편(갈아입기용)을 먼저, 그다음 나머지(iOS otherStageDownloads).
        // 연결 화면에서 받던 것을 여기로 옮겼다 — 연결 화면은 고른 단계만 받는다.
        const detail = await profile
        let others: number[] = []
        try {
          others = buildCallStageCatalog(detail)
            .stages.filter((stage) => stage.isUnlocked && stage.index !== loaded.stage)
            .map((stage) => stage.index)
        } catch {
          others = []
        }
        const sets = await Promise.all(
          others.map((index) =>
            callApi
              .clips(numericId, index, controller.signal)
              // 서버가 그 단계 세트가 없으면 아래 단계로 내려 준다(ADR-0015). 그때는 담지 않는다.
              .then((set) => (set.stage === index ? (set.idle?.good ?? []).map((clip) => clip.url).filter(Boolean) : []))
              .catch((): string[] => []),
          ),
        )
        if (controller.signal.aborted) return
        const firsts = sets.map((urls) => urls[0]).filter((url): url is string => Boolean(url))
        callMediaCache.appendDraining([...firsts, ...sets.flat()].filter((url) => !callMediaCache.isCached(url)))
      })
      .catch(() => {})

    void callApi
      .actionList(numericId, stageIndex, controller.signal)
      .then((loaded) => {
        setActions(loaded.actions)
        setActionsLockedReason(loaded.lockedReason)
      })
      .catch(() => {})

    // 회선을 이어받지 못했으면(새로고침 직행) 여기서 연다.
    void voice.connect()

    // 통화가 곧 미션이다. 시작을 서버에 남겨야 끝날 때 단계를 올릴 수 있다.
    void startCallSession()

    return () => controller.abort()
  }, [isGirlfriend, numericId, stageIndex, startCallSession, voice])

  // 첫 마디는 클립 준비를 기다리지 않는다. 통화 행이 만들어지면 바로.
  // 소리는 다른 턴처럼 회선으로 온다 — 미리 받아 둘 것이 없다.
  useEffect(() => {
    if (callState !== 'ready' || openedOpening.current) return
    openedOpening.current = true
    void turn.startOpening()
    // turn.startOpening 은 안정적이지 않아도 한 번만 부르면 된다.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [callState])

  // 여자친구 자유 통화에서만 지난 통화 내용을 옆 패널에 이어 붙인다.
  useEffect(() => {
    if (!isGirlfriend || !Number.isFinite(numericId) || callState !== 'ready') return
    const currentCallID = callId.current
    if (currentCallID == null) return
    const controller = new AbortController()
    void conversationApi
      .messages(numericId, 30, controller.signal)
      .then((rows) => setPastCallMessages(mapPastCallMessages(rows, currentCallID, t)))
      .catch(() => {
        if (!controller.signal.aborted) setPastCallMessages([])
      })
    return () => controller.abort()
  }, [callState, isGirlfriend, numericId, t])

  /* ------------------------------ 정리 ------------------------------ */

  useEffect(() => {
    const onPageHide = () => {
      voice.close({ keepalive: true })
      // 탭을 닫거나 새로고침해도 판은 열어 둔다 — 서버 타임라인에 이탈만 남긴다.
      if (!isGirlfriendRef.current && resultRef.current === null && callId.current !== null) {
        callApi.leave(callId.current, { keepalive: true })
      }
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
  const turnsExhausted = !isGirlfriend && (usedTurns >= maxTurns || runClosed)
  // 턴을 쌓아야 열리던 조건은 뺐다(iOS bb517df) — 잠긴 이유가 화면에 드러나지 않아 고장으로 읽혔고,
  // 몇 마디 만에 고백하는 것도 이 판의 선택이다.
  const canConfess =
    !isGirlfriend &&
    callState === 'ready' &&
    !isFinishing &&
    !didConfess &&
    !turn.isSending &&
    !turn.subtitlePresenting
  /**
   * 막는 것은 **보낼 수 없는 상태**뿐이다 — 말하는 중에도 끼어들 수 있다(접수 왕복 중복만 isSending 이 막는다).
   * 예외는 첫 마디다. 첫 마디 스트림이 열려 있는 동안(`isOpening`)은 끼어들지 않는다.
   */
  const canSubmit =
    callState === 'ready' &&
    !isFinishing &&
    !didConfess &&
    !turnsExhausted &&
    !dailyReplyLimitReached &&
    !creditExhausted &&
    !turn.isSending &&
    !turn.isOpening
  // 음성 전사 콜백이 지금 차례인지 볼 때 쓴다(콜백은 효과 안에 묶여 있다).
  const canSubmitRef = useRef(canSubmit)
  canSubmitRef.current = canSubmit
  const canSend = input.trim().length > 0 && canSubmit

  // 받아 둔 대기 영상만 돌린다(`playableIdlePool`). 캐시는 통화 중 수십 편이 차례로 떨어지는데,
  // 대기 영상과 무관한 파일이 떨어질 때마다 새 배열을 주면 무대가 순환을 처음으로 되돌린다 —
  // 내용(주소 목록)이 그대로면 같은 배열을 준다.
  const idlePool = useMemo(() => {
    void cacheGeneration
    const pool = clips?.idle?.[mood] ?? []
    const resolved = pool.length > 0 ? pool : Object.values(clips?.idle ?? {}).flat()
    return playableIdlePool(
      resolved.map((clip) => clip.url),
      (url) => callMediaCache.isCached(url),
      (url) => callMediaCache.playbackUrl(url),
    )
  }, [clips, mood, cacheGeneration])
  const idleKey = idlePool.join('\n')
  // eslint-disable-next-line react-hooks/exhaustive-deps -- 내용이 같으면 같은 배열(위 주석)
  const idleUrls = useMemo(() => idlePool, [idleKey])

  /** 현재 대화 턴의 메시지 + 흐르는 꼬리(가상 -2). */
  const currentTurnMessages = useMemo<CallMessage[]>(() => {
    const ids = new Set(turn.turnMessageIds)
    const current = turn.messages.filter((message) => ids.has(message.id))
    if (turn.provisionalSubtitle)
      current.push({ id: PROVISIONAL_SUBTITLE_ID, fromMe: false, text: turn.provisionalSubtitle, turnKey: -1 })
    return current
  }, [turn.messages, turn.turnMessageIds, turn.provisionalSubtitle])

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
      { id: PAST_CALL_DIVIDER_ID, fromMe: false, text: t('이번 통화'), kind: 'divider', turnKey: -1 },
      ...currentCallHistoryMessages,
    ]
  }, [currentCallHistoryMessages, pastCallMessages, t])

  const latest = currentTurnMessages.filter(message => !message.fromMe).at(-1) ?? null

  // 펼친 목록은 맨 아래에 붙어 있을 때만 따라간다. 위로 올려 읽는 중이면 밀어내지 않는다.
  useEffect(() => {
    const node = historyList.current
    if (!node || !showTranscript || !historyAtBottom) return
    node.scrollTop = node.scrollHeight
  }, [showTranscript, historyAtBottom, expandedMessages])

  const showsWardrobeButton = isGirlfriend && wardrobe.filter((option) => option.unlocked ?? true).length > 1

  /* ------------------------------ 동작 ------------------------------ */

  /**
   * 통화를 끝내고 결과 화면으로 넘어간다 — iOS `finishConversation`.
   * 판정은 서버 몫이다. 정산이 준 마지막 대사는 같은 속도로 흘려보낸 뒤 결과를 연다.
   */
  const finishConversation = useCallback(
    (guess: boolean) => {
      if (resultRef.current !== null || finishing.current || turn.isSending || turn.subtitlePresenting) return
      // 통화가 끝나면 추천도 끝이다 — 정산·결말 대사가 도는 동안 버튼을 남기지 않는다.
      turn.hideSuggestions()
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
          const justCompleted = outcome.mission_stage ?? activeIndex ?? 0
          setCompletedStage(justCompleted)
          setResult(cleared ? 'success' : 'fail')
          finishing.current = false
          setIsFinishing(false)
        } catch (error) {
          finishing.current = false
          setIsFinishing(false)
          if (error instanceof ApiError && error.code === 'CALL_RUN_CLOSED') {
            // 서버가 이 판을 이미 접었다(run 소실 — 이어하기로 오래 열려 있던 판에서 생길 수 있다).
            // 같은 id 로 다시 시도해도 같은 409 라 갇힌다. 새 판으로 처음부터 다시 연다.
            callId.current = null
            restartRef.current()
            return
          }
          // 같은 id 를 보존한다. 종료 API 가 멱등이라 재시도가 안전하다.
          setCallError('finish')
        }
      })()
    },
    [activeIndex, applyStage, characterId, turn],
  )

  useEffect(() => {
    finishRef.current = finishConversation
  }, [finishConversation])

  // 결과가 준비되면 안내 층을 걷고, 통화 소리를 끊는다 — 결말 영상 위로 목소리가 겹치지 않게.
  useEffect(() => {
    if (result === null) return
    setWrappingUp(false)
    wrappingUpRef.current = false
    turn.hideSuggestions()
    turn.stopSpeech()
    replay.stop()
    voice.close()
    clearBillingTick()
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
    else if (turnsExhausted) setShowWrapUpConfirm(true)
    else setShowConfessConfirm(true)
  }, [isGuest, turnsExhausted])

  /** 자판과 STT가 함께 쓰는 전송 경로. */
  const sendText = useCallback((raw: string): boolean => {
    const text = raw.trim()
    if (!text || !canSubmit) return false
    if (isGuest && guestCallGate.exhausted(guestLimit)) {
      setGuestBlock({ kind: 'turns', limit: guestLimit })
      return false
    }
    if (isGuest) guestCallGate.spend()
    replay.stop()
    void turn.send(text)
    return true
  }, [canSubmit, guestLimit, isGuest, replay, turn])

  const send = useCallback(() => {
    if (!sendText(input)) return
    setInput('')
    // 모바일 웹은 보낸 뒤에도 입력칸에 포커스가 남아 키보드가 영상을 가린 채 떠 있었다.
    // 터치 기기에서는 보내면 키보드를 내린다. PC 는 이어 치도록 포커스를 둔다.
    if (window.matchMedia?.('(pointer: coarse)').matches) inputElement.current?.blur()
  }, [input, sendText])

  useEffect(() => {
    gate.onOpen = () => {
      if (!voice.isConnected || dictatingRef.current) return
      speechOverlappedCharacterRef.current = speech.isSpeaking
      setPartialTranscript('')
      dictatingRef.current = true
      setIsDictating(true)
      voice.setDictating(true)
    }
    gate.onClose = () => {
      if (!dictatingRef.current) return
      pendingSpeechSegmentsRef.current.push({
        overlappedCharacter: speechOverlappedCharacterRef.current,
        longEnough: gate.lastSpeechWasLongEnough(),
      })
      dictatingRef.current = false
      setIsDictating(false)
      voice.setDictating(false)
    }
    return () => {
      gate.onOpen = null
      gate.onClose = null
    }
  }, [gate, speech, voice])

  useEffect(() => {
    if (!isConnected || !voice.hasMicrophone) return
    gate.start()
    return () => {
      gate.stop()
      if (dictatingRef.current) {
        dictatingRef.current = false
        setIsDictating(false)
        voice.setDictating(false)
      }
    }
  }, [gate, isConnected, voice])

  useEffect(() => {
    // 중간 결과는 입력칸에 비추되 실제 입력값과 섞지 않는다. 확정된 문장만 보낸다.
    voice.onTranscript = (said, final, review) => {
      // 크레딧 소진 중에는 들은 말을 쓰지도, 줄 세우지도 않는다.
      if (creditExhaustedRef.current) {
        setPartialTranscript('')
        return
      }
      if (!final) {
        const partial = said.trim()
        gate.setCompletionHint(partial)
        setPartialTranscript(isOverlappingBackchannel(partial, speechOverlappedCharacterRef.current) ? '' : partial)
        return
      }
      if (!dictatingRef.current) setPartialTranscript('')
      const recognized = said.trim()
      const segment = pendingSpeechSegmentsRef.current.shift()
      if (!segment || !recognized || !segment.longEnough) return
      // The STT service marks filler-only or steady-noise segments as suspect.
      // They should not become a draft or a call turn.
      if (review) return
      // A standalone backchannel during character speech is neither a new user
      // turn nor a draft message. Longer replies are still handled normally.
      if (isOverlappingBackchannel(recognized, segment.overlappedCharacter)) return

      // 타이핑하던 글이나 확인 대기 문장이 있으면 자동 전송하지 않는다.
      const manual = inputRef.current.trim()
      const text = manual ? `${manual} ${recognized}` : recognized
      if (manual) {
        // 이미 타이핑하던 내용에는 인식된 말을 이어 붙이고 사용자가 확인한다.
        inputRef.current = text
        setInput(text)
        inputElement.current?.focus({ preventScroll: true })
        return
      }
      if (sendText(text)) return
      // 지금 차례가 아니면 줄 세웠다가 보낼 수 있게 되는 순간 보낸다(아래 효과).
      if (!canSubmitRef.current) {
        pendingVoiceRef.current = pendingVoiceRef.current ? `${pendingVoiceRef.current} ${text}` : text
      }
    }
    return () => {
      voice.onTranscript = null
    }
  }, [gate, sendText, voice])

  useEffect(() => {
    if (!turnsExhausted && !dailyReplyLimitReached) return
    setMicMuted(true)
    gate.setMuted(true)
  }, [dailyReplyLimitReached, gate, turnsExhausted])

  // 줄 세워 둔 음성 발화는 보낼 수 있게 되는 순간 보낸다.
  useEffect(() => {
    if (!canSubmit || !pendingVoiceRef.current) return
    const text = pendingVoiceRef.current
    pendingVoiceRef.current = ''
    pendingSpeechSegmentsRef.current = []
    sendText(text)
  }, [canSubmit, sendText])

  // 이어하기로 돌아온 판이 턴을 다 쓴 상태면 마지막 턴 직후와 같은 자리 — 고백만 남았다.
  useEffect(() => {
    if (!runClosed || callState !== 'ready' || isGirlfriend) return
    if (resultRef.current !== null || finishing.current || didConfessRef.current) return
    setShowWrapUpConfirm(true)
  }, [callState, isGirlfriend, runClosed])

  /** 재도전 — 턴과 고백 기록을 비우고 새 통화 세션으로 처음부터 다시(오프닝도 다시). */
  const restart = useCallback(() => {
    setCompletedStage(null)
    setRunClosed(false)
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
    inputRef.current = ''
    pendingVoiceRef.current = ''
    setIsDictating(false)
    dictatingRef.current = false
    setMicMuted(false)
    gate.setMuted(false)
    creditExhaustedRef.current = false
    setCreditExhausted(false)
    setCreditResume('idle')
    setCreditShort(null)
    applyBilling(null)
    turn.reset()
    openedOpening.current = false
    void voice.connect()
    void startCallSession()
  }, [applyBilling, gate, startCallSession, turn, voice])

  useEffect(() => {
    restartRef.current = restart
  }, [restart])

  /** 성공 — 단계 선택 화면이 CLEAR → UNLOCK 전환을 맡는다(iOS StageUnlockTransition). */
  const goNextStage = useCallback(() => {
    if (completedStage === null) return
    navigate(`/call/${characterId}/stage`, {
      replace: true,
      state: {
        stageUnlockTransition: {
          completedStageIndex: completedStage,
          unlockedStageIndex: completedStage + 1,
        },
      },
    })
  }, [characterId, completedStage, navigate])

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

      callMediaCache.stopDraining()
      void (async () => {
        let loaded: CallClips
        try {
          loaded = await callApi.clips(numericId, index)
        } catch {
          return
        }
        // 서버가 요청한 단계 세트를 확인한 즉시 화면부터 바꾼다. 예전에는 첫 idle 영상을
        // Blob으로 전부 받을 때까지 최대 3초 기다린 뒤 setClips를 해서, 선택해도 이전 영상이
        // 그대로인 것처럼 보였다. 원격 URL로 먼저 스트리밍하고 캐시는 뒤에서 채운다.
        if (loaded.stage !== index) return
        const idles = (loaded.idle?.good ?? []).map((clip) => clip.url).filter(Boolean)
        setLiveStage(next)
        setClips(loaded)
        setMood('good')
        setCacheGeneration((v) => v + 1)

        const background = idles.filter((url) => url && !callMediaCache.isCached(url))
        callMediaCache.startDraining(background)
        const list = await callApi.actionList(numericId, index).catch(() => null)
        setActions(list?.actions ?? [])
        setActionsLockedReason(list?.lockedReason ?? null)
      })()
    },
    [activeIndex, numericId, wardrobe, wardrobeCatalog],
  )

  const playAction = useCallback((url: string) => {
    setShowActions(false)
    turn.playActionClip(url)
  }, [turn])

  const reloadActions = useCallback(() => {
    void callApi.actionList(numericId, activeIndex).then((list) => {
      setActions(list.actions)
      setActionsLockedReason(list.lockedReason)
    }).catch(() => {})
  }, [activeIndex, numericId])

  /**
   * 특별행동 한 편을 연다. 유료면 확인 대화상자를 거쳐 오고, 무료(웹, 가격 0)면 바로 온다.
   * 어느 쪽이든 같은 구매 API 에 화면이 본 가격을 그대로 싣는다 — 무료는 0.
   */
  const unlockAction = useCallback(async (action: CallAction) => {
    if (!action.asset_ref || action.credit_price == null || action.credit_price < 0 || purchasingAction) return
    setPurchasingAction(true)
    try {
      const purchased = await callApi.purchaseAction(
        numericId,
        action.asset_ref,
        action.credit_price,
        crypto.randomUUID(),
      )
      setActions((current) => current.map((item) => (
        item.asset_ref === action.asset_ref
          ? { ...item, url: purchased.url, locked: false, lock_reason: null, owned: true }
          : item
      )))
      setPendingActionPurchase(null)
      playAction(purchased.url)
    } catch (cause) {
      setPendingActionPurchase(null)
      if (webLimitOf(cause)?.kind === 'freeUnlock') {
        // 오늘 무료로 열 수 있는 횟수를 다 썼다 — 재시도로 풀리지 않으니 내일을 안내한다.
        setActionNotice({ title: DAILY_FREE_UNLOCK_LIMIT_TITLE, message: DAILY_FREE_UNLOCK_LIMIT_MESSAGE })
      } else if (cause instanceof ApiError && cause.code === 'IDENTITY_VERIFICATION_REQUIRED') {
        setShowActionIdentityPrompt(true)
      } else if (cause instanceof ApiError && cause.code === 'ADULT_SELF_DECLARATION_REQUIRED') {
        useAudienceStore.getState().openGatePrompt('self_declare', reloadActions)
      } else if (cause instanceof ApiError && cause.code === 'REGION_RESTRICTED') {
        useAudienceStore.getState().openGatePrompt('blocked')
      } else if (cause instanceof ApiError && cause.code === GIRLFRIEND_REQUIRED_CODE) {
        // 여자친구 전에는 특별행동을 열 수 없다(403) — 시트 잠금과 같은 안내.
        setActionNotice({ title: GIRLFRIEND_LOCK_TITLE, message: GIRLFRIEND_LOCK_MESSAGE })
        reloadActions()
      } else if (cause instanceof ApiError && cause.code === 'ADULT_REQUIRED') {
        setActionNotice({ title: '이용할 수 없는 콘텐츠예요', message: '이 행동은 이용할 수 없어요.' })
      } else if (cause instanceof ApiError && cause.code === 'INSUFFICIENT_CREDIT') {
        setActionNotice({ title: '크레딧이 부족해요', message: '크레딧을 충전한 뒤 다시 해금해 주세요.', recharge: true })
      } else {
        setActionNotice({ title: '해금하지 못했어요', message: cause instanceof Error ? cause.message : '잠시 후 다시 시도해 주세요.' })
      }
    } finally {
      setPurchasingAction(false)
    }
  }, [numericId, playAction, purchasingAction, reloadActions])

  const buyPendingAction = useCallback(() => {
    if (pendingActionPurchase) void unlockAction(pendingActionPurchase)
  }, [pendingActionPurchase, unlockAction])

  const pickAction = useCallback((action: CallAction) => {
    if (!action.locked && action.url) {
      playAction(action.url)
      return
    }
    // 여자친구 전 잠금 — 시트가 통째로 잠겨 있어 여기 올 일이 없지만, 와도 아무것도 하지 않는다.
    if (action.lock_reason === GIRLFRIEND_REQUIRED) return
    setShowActions(false)
    if (action.lock_reason === 'identity_verification_required') {
      setShowActionIdentityPrompt(true)
      return
    }
    if (action.lock_reason === 'adult_required') {
      setActionNotice({ title: '이용할 수 없는 콘텐츠예요', message: '이 행동은 이용할 수 없어요.' })
      return
    }
    // 해외 접속(2026-10-07): 통화를 끊지 않고 그 자리에서 18세 이상 확인 → 목록만 다시 받는다.
    if (action.lock_reason === 'self_declaration_required') {
      if (isGuest) {
        setShowActionIdentityPrompt(true)
        return
      }
      useAudienceStore.getState().openGatePrompt('self_declare', reloadActions)
      return
    }
    if (action.lock_reason === 'region_restricted') {
      useAudienceStore.getState().openGatePrompt('blocked')
      return
    }
    if (action.lock_reason === 'purchase_required') {
      // 웹은 비공개 구역 밖의 특별행동을 무료(가격 0)로 준다 — 묻지 않고 바로 연다.
      if (isFreeUnlock(action.credit_price)) {
        void unlockAction(action)
        return
      }
      setPendingActionPurchase(action)
      return
    }
    setActionNotice({ title: '영상을 열 수 없어요', message: '잠시 후 다시 시도해 주세요.' })
  }, [isGuest, playAction, reloadActions, unlockAction])

  const leaveForIdentity = useCallback(() => {
    if (isGuest) {
      leaveForLogin()
      return
    }
    // 인증하고 돌아오면 같은 판을 잇는다 — 닫지 않는다.
    if (callId.current !== null) {
      if (isGirlfriend) callApi.abandon(callId.current)
      else callApi.leave(callId.current)
    }
    allowNavigation.current = true
    const returnTo = `${window.location.pathname}${window.location.search}`
    navigate(`/identity-verification?returnTo=${encodeURIComponent(returnTo)}`)
  }, [isGirlfriend, isGuest, leaveForLogin, navigate])

  const leaveForRecharge = useCallback(() => {
    if (callId.current !== null) {
      if (isGirlfriend) callApi.abandon(callId.current)
      else callApi.leave(callId.current)
    }
    allowNavigation.current = true
    navigate('/my')
  }, [isGirlfriend, navigate])

  /**
   * 목소리가 있는 언어로 바꾸고 그 자리에서 다시 건다. 바꾸는 법은 설정 화면의 언어 바꾸기와 같다 —
   * 화면 언어를 바꾸고, 회원은 계정 선호에 저장한다(게스트는 `callApi.start` 가 화면 언어로 대화 언어를 맞춘다).
   */
  const switchCallLanguage = useCallback(async (next: AppLocale) => {
    if (switchingCallLanguage) return
    setSwitchingCallLanguage(true)
    setLocale(next)
    try {
      if (!isGuest) await memberApi.updatePreferences({ preferred_locale: next }).catch(() => undefined)
      setVoiceLanguageBlock(null)
      await startCallSession()
    } finally {
      setSwitchingCallLanguage(false)
    }
  }, [isGuest, setLocale, startCallSession, switchingCallLanguage])

  /**
   * 충전 시트를 통화 화면 위에서 연다 — 통화를 끊지 않는다. 게스트는 결제할 수 없으니 로그인으로,
   * 결제가 꺼진 빌드는 예전처럼 MY 로 보낸다.
   */
  const openRecharge = useCallback((purpose: 'start' | 'exhausted' | 'action') => {
    if (isGuest) {
      leaveForLogin()
      return
    }
    if (!PAYMENTS_ENABLED) {
      leaveForRecharge()
      return
    }
    setRechargeFor(purpose)
    void memberApi.me().then((profile) => setRechargeBalance(profile.credit_balance)).catch(() => {})
  }, [isGuest, leaveForLogin, leaveForRecharge])

  /**
   * 충전했거나 [다시 시도]를 눌렀다 — tick 이 200 이면 막을 걷고 같은 통화를 잇는다.
   * 첫 마디를 못 들은 채 소진됐으면 첫 마디를 다시 청한다.
   */
  const resumeAfterCredit = useCallback(async () => {
    const id = callId.current
    if (!creditExhaustedRef.current || id === null) return
    setCreditResume('checking')
    try {
      const response = await callApi.tick(id)
      if (callId.current !== id) return
      creditExhaustedRef.current = false
      setCreditExhausted(false)
      setCreditResume('idle')
      applyBilling(parseCallBilling(response))
      if (!micMutedBeforeCreditOut.current && voice.hasMicrophone) {
        setMicMuted(false)
        gate.setMuted(false)
      }
      if (turn.messages.length === 0) void turn.startOpening()
    } catch (error) {
      setCreditResume(creditShortageOf(error) ? 'short' : 'failed')
    }
  }, [applyBilling, gate, turn, voice])

  const badgeText = stageBadgeText(activeStage, memberStage)
  const localizedBadgeText = locale === 'ko-KR'
    ? badgeText
    : badgeText.replace(/^스테이지\s*/, locale === 'ja-JP' ? 'ステージ ' : locale === 'hi-IN' ? 'स्टेज ' : locale === 'es-ES' ? 'Etapa ' : 'Stage ')

  /* ------------------------------ 웹 통화 무대 ------------------------------ */
  const connectionLabel = callState === 'error'
    ? t('연결 확인이 필요해요')
    : callState === 'starting'
      ? t('통화 준비 중')
      : isConnected && (micMuted || !voice.hasMicrophone) && !speakerOn
        ? t('텍스트로 대화 중')
        : t(isConnected ? '음성 연결됨' : '음성 연결 중')
  const closeTranscript = () => {
    setShowTranscript(false)
    transcriptToggle.current?.focus({ preventScroll: true })
  }

  return (
    <div ref={callViewport} className="videocall">
      <header className="videocall__header">
        <button
          type="button"
          className="videocall__back"
          aria-label={t('뒤로')}
          onClick={() => {
            // 뒤로가기는 "잠깐 나가기"다 — 판은 열어 두고 다음에 이어서 한다.
            if (result === null) leaveForLater()
            else goBackFromCall()
          }}
        >
          <Icon name="chevron_left" size={22} />
        </button>
        <div className="videocall__identity">
          <h1>{name || t('영상통화')}</h1>
          <span className={'videocall__connection' + (callState === 'ready' && isConnected ? ' is-connected' : '')} role="status">
            <i aria-hidden="true" />{connectionLabel}
          </span>
          {isConnected && (
            <span className={'videocall__mic-status' + (micMuted || !voice.hasMicrophone ? ' is-muted' : '')} aria-live="polite">
              <Icon name={micMuted || !voice.hasMicrophone ? 'mic_off' : isDictating ? 'graphic_eq' : 'mic'} size={13} filled />
              {t(micMuted || !voice.hasMicrophone ? '마이크 꺼짐' : isDictating ? '음성 인식 중' : '마이크 켜짐 · 자동 감지')}
            </span>
          )}
          {/* 여자친구 통화의 분 단위 가격 — 서버가 이 통화에 과금할 때만 작게 */}
          {billedPerMinute > 0 && perMinuteLabel > 0 && (
            <span className="videocall__rate-hint">
              <Icon name="diamond" size={10} filled bold />
              {t('callCredit.hint').replace('{n}', String(perMinuteLabel))}
            </span>
          )}
        </div>
        {!isGirlfriend && (
          <div className="videocall__mission">
            <span>{localizedBadgeText}</span>
            <strong className={remainingTurns <= 3 ? 'is-warning' : undefined}>
              {Math.min(usedTurns, maxTurns)}<small> / {maxTurns}{locale === 'ko-KR' ? '턴' : locale === 'ja-JP' ? '回' : locale === 'hi-IN' ? ' मौके' : locale === 'es-ES' ? '' : ''}</small>
            </strong>
            <AffinityMeter affinity={turn.affinity} usedTurns={turn.usedTurns} />
          </div>
        )}
        <button
          type="button"
          className="videocall__end"
          aria-label={t('통화 종료')}
          onClick={() => {
            if (result === null && isGirlfriend) leaveWithoutSettling()
            else if (result === null) setShowLeaveConfirm(true)
            else goBackFromCall()
          }}
        >
          <Icon name="call_end" size={20} filled /><span>{t('통화 종료')}</span>
        </button>
        {!isGirlfriend && (
          <button
            type="button"
            className={'videocall__mobile-confess' + (canConfess ? ' is-on' : '')}
            disabled={!canConfess}
            onClick={onConfessTap}
          >
            <Icon name="favorite" size={15} filled />
            <span>{t('고백하기')}</span>
          </button>
        )}
      </header>

      <div className="videocall__workspace">
        <section className="videocall__stage" aria-label={t('캐릭터 영상')} data-theme="dark">
          {/* 마이크 안내는 영상 위 작은 알림으로 띄운다. 아래 독(dock)에 두면 독이 높아지면서
              자막을 덮었다. 권한 문제면 그 자리에서 다시 켤 수 있게 한다. */}
          {micError && !isDictating && (
            <div className="videocall__mic-toast" role="status">
              <Icon name="mic_off" size={16} filled />
              <span>{t(micError)}</span>
              {!voice.hasMicrophone && (
                <button type="button" className="videocall__mic-toast-action" onClick={() => { void enableMicrophone() }}>
                  {t('마이크 켜기')}
                </button>
              )}
              <button type="button" className="videocall__mic-toast-close" aria-label={t('닫기')} onClick={() => setMicError(null)}>
                <Icon name="close" size={16} />
              </button>
            </div>
          )}
          <CallVideoStage
            idleUrls={idleUrls}
            overlayUrl={turn.overlay?.url ?? null}
            overlayPlaying={turn.overlay?.playing ?? false}
            overlayRate={turn.overlay?.rate ?? 1}
            idleRate={idleRate}
            muted
            onOverlayReady={turn.handleOverlayReady}
            onOverlayEnded={turn.handleOverlayEnded}
          />
          {!isGirlfriend && <AffinityMeter affinity={turn.affinity} usedTurns={turn.usedTurns} />}
          {showSubtitle && latest && (
            <div className="videocall__subtitles">
              <SubtitleBubble
                key={latest.id}
                message={latest}
                name={name}
                onTap={() => { setShowTranscript(true); setHistoryAtBottom(true) }}
              />
            </div>
          )}
        </section>
        {showTranscript && (
          <aside
            className="videocall__transcript"
            id="call-transcript"
            aria-label={locale === 'ko-KR' ? '이번 통화 대화 내용' : locale === 'ja-JP' ? '今回の通話内容' : locale === 'hi-IN' ? 'इस कॉल की बातचीत' : locale === 'es-ES' ? 'Conversación de esta llamada' : 'Conversation from this call'}
            onKeyDown={(event) => { if (event.key === 'Escape') { event.stopPropagation(); closeTranscript() } }}
          >
            <div className="videocall__transcript-head">
              <div><p>THIS CALL</p><h2>{t('대화 내용')}</h2></div>
              <button type="button" aria-label={t('대화 내용 닫기')} onClick={closeTranscript}><Icon name="close" size={20} /></button>
            </div>
            <div
              className="videocall__transcript-list"
              ref={historyList}
              onScroll={(event) => {
                const node = event.currentTarget
                setHistoryAtBottom(node.scrollTop + node.clientHeight >= node.scrollHeight - 24)
              }}
            >
              {expandedMessages.length === 0 ? (
                <div className="videocall__transcript-empty"><Icon name="chat_bubble_outline" size={28} /><p>{t('통화 중 나눈 이야기가\n여기에 쌓여요.').split('\n').map((line, index) => <span key={line}>{index > 0 && <br />}{line}</span>)}</p></div>
              ) : expandedMessages.map((message) => {
                if (message.kind === 'divider') {
                  return <div key={message.id} className="videocall__history-divider">{message.text}</div>
                }
                return (
                  <div key={message.id} className="videocall__transcript-row">
                    <strong className={message.fromMe ? 'is-mine' : undefined}>
                      {message.fromMe ? t('나') : name}
                    </strong>
                    <span>{message.text}</span>
                  </div>
                )
              })}
              {!historyAtBottom && (
                <button type="button" className="videocall__chatlog-bottom" aria-label={t('최신 대화로')} onClick={() => {
                  const node = historyList.current
                  if (node) node.scrollTo({ top: node.scrollHeight, behavior: 'smooth' })
                  setHistoryAtBottom(true)
                }}><Icon name="arrow_downward" size={18} /></button>
              )}
            </div>
          </aside>
        )}
      </div>

      <footer className="videocall__dock">
        <div className="videocall__feedback">
          {turn.errorMessage && !callError && (
            <div className="videocall__error" role="alert">
              {/* 서버 문구는 그대로, 화면이 고른 문구(한국어 키)는 번역해서 — 모르는 키는 t 가 그대로 돌려준다. */}
              <span>{t(turn.errorMessage)}</span>
              <button type="button" onClick={turn.clearError}>
                {t('확인')}
              </button>
            </div>
          )}

          {replay.error && !turn.errorMessage && !callError && (
            <div className="videocall__error" role="alert">
              <span>{t(replay.error)}</span>
              <button type="button" onClick={replay.stop}>{t('확인')}</button>
            </div>
          )}

          {creditShort && (
            <div className="videocall__error" role="alert">
              <span>
                {t('callCredit.startShortTitle')}
                {' · '}
                {creditShort.required !== null
                  ? t('callCredit.startShortRequired').replace('{n}', String(creditShort.required))
                  : t('callCredit.startShortGeneric')}
                {creditShort.available !== null && ` (${t('callCredit.available').replace('{n}', String(creditShort.available))})`}
              </span>
              <button type="button" onClick={() => goBackFromCall()}>
                {t('나가기')}
              </button>
              <button type="button" onClick={() => openRecharge('start')}>
                {t('callCredit.recharge')}
              </button>
            </div>
          )}

          {callError && (
            <div className="videocall__error" role="alert">
              <span>
                {callError === 'start'
                  ? t('통화를 시작하지 못했어요. 다시 시도해 주세요.')
                  : t('결과 저장에 실패했어요. 다시 시도하면 같은 통화를 안전하게 정산해요.')}
              </span>
              {/* 시작 실패에는 "나가기"도 준다 — 재시도만 있으면 갇힌다(iOS callRecovery == .start). */}
              {callError === 'start' && (
                <button type="button" onClick={() => goBackFromCall()}>
                  {t('나가기')}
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
                {t('다시 시도')}
              </button>
            </div>
          )}
        </div>

        <div className="videocall__toolbar">
          <div className="videocall__tools" role="group" aria-label={t('통화 도구')}>
            <button type="button" className="videocall__tool pressable" aria-label={t(showSubtitle ? '자막 끄기' : '자막 켜기')} aria-pressed={showSubtitle} onClick={() => setShowSubtitle((value) => !value)}>
              <Icon name="closed_caption" size={21} filled={showSubtitle} /><span>{t('자막')}</span>
            </button>
            <button
              type="button"
              className={'videocall__tool videocall__tool--mic pressable' + (!micMuted && voice.hasMicrophone ? ' is-on' : '') + (isDictating ? ' is-dictating' : '')}
              aria-label={t(micMuted || !voice.hasMicrophone ? '마이크 켜기' : '마이크 끄기')}
              disabled={!isConnected || turnsExhausted || creditExhausted}
              onClick={() => {
                if (!voice.hasMicrophone) { void enableMicrophone(); return }
                const next = !micMuted
                setMicMuted(next)
                gate.setMuted(next)
              }}
            >
              <Icon name={micMuted || !voice.hasMicrophone ? 'mic_off' : 'mic'} size={21} filled /><span>{t('마이크')}</span>
            </button>
            <button
              type="button"
              className={'videocall__tool videocall__tool--speaker pressable' + (speakerOn ? '' : ' is-off')}
              aria-label={t(speakerOn ? '스피커 끄기' : '스피커 켜기')}
              onClick={() => setSpeakerOn((value) => !value)}
            >
              <Icon name={speakerOn ? 'volume_up' : 'volume_off'} size={21} filled /><span>{t('스피커')}</span>
            </button>
            <button type="button" className={'videocall__tool' + (turn.actionLoading ? ' is-loading' : '')} aria-label={t('행동')} disabled={creditExhausted} onClick={() => setShowActions(true)}>
              <Icon name="auto_fix_high" size={21} /><span>{t('행동')}</span>
            </button>
            {showsWardrobeButton && (
              <button type="button" className="videocall__tool videocall__tool--wardrobe" aria-label={t('갈아입기')} disabled={creditExhausted} onClick={() => setShowWardrobe(true)}>
                <Icon name="apparel" size={21} /><span>{t('옷장')}</span>
              </button>
            )}
            <button
              type="button"
              ref={transcriptToggle}
              className="videocall__tool videocall__tool--transcript"
              aria-label={t('대화 내용')}
              aria-expanded={showTranscript}
              aria-controls="call-transcript"
              onClick={() => { setShowTranscript((value) => !value); setHistoryAtBottom(true) }}
            >
              <Icon name="chat" size={21} /><span>{t('대화')}</span>
            </button>
          </div>
          {!isGirlfriend && (
            <button
              type="button"
              className={'videocall__confess' + (canConfess ? ' is-on' : '')}
              disabled={!canConfess}
              onClick={onConfessTap}
            >
              <Icon name="favorite" size={17} filled />{t('고백하기')}
            </button>
          )}
        </div>
        <div className="videocall__reply-slot">
          <CallReplySuggestions key={turn.suggestionTurnId ?? 'hidden'} items={turn.suggestions} loading={turn.suggestionsLoading} onPick={text => { setInput(text); inputElement.current?.focus() }} />
        </div>

        <div className="videocall__input-row">
          <textarea
            ref={inputElement}
            className={'videocall__input' + (partialTranscript ? ' is-transcribing' : '')}
            aria-label={t('통화 메시지')}
            value={input}
            rows={1}
            enterKeyHint="send"
            disabled={turnsExhausted || creditExhausted || callState !== 'ready' || isFinishing || didConfess}
            placeholder={
              partialTranscript || (creditExhausted ? t('callCredit.inputLocked') : turnsExhausted
                ? (locale === 'ko-KR'
                    ? maxTurns + '턴을 모두 썼어요'
                    : locale === 'ja-JP'
                      ? `${maxTurns}回の会話をすべて使いました`
                      : locale === 'hi-IN' ? `बातचीत के सभी ${maxTurns} मौके इस्तेमाल हुए` : locale === 'es-ES' ? `Usaste los ${maxTurns} turnos` : `All ${maxTurns} turns used`)
                : callState !== 'ready'
                  ? t('통화가 연결되면 메시지를 보낼 수 있어요')
                  : t(turn.isOpening ? '첫 마디를 듣는 중...' : '메시지 입력...'))
            }
            onChange={(event) => setInput(event.target.value)}
            onKeyDown={(event) => {
              if (event.key === 'Enter' && !event.shiftKey && !event.nativeEvent.isComposing) {
                event.preventDefault()
                send()
              }
            }}
          />
          <button type="button" className={'videocall__send' + (canSend ? ' is-on' : '')} aria-label={t('보내기')} disabled={!canSend} onClick={send}>
            {turn.isSending ? <div className="spinner" /> : <Icon name="arrow_upward" size={20} />}
          </button>
        </div>
        <p className="videocall__input-hint">{t('Enter로 전송')} <span>·</span> {t('Shift + Enter로 줄바꿈')}</p>
      </footer>

      <ConfirmDialog
        open={showMicHelp}
        title={t('마이크 접근이 꺼져 있어요')}
        message={t('브라우저의 사이트 설정에서 마이크를 허용한 뒤 통화를 다시 시작해 주세요. 마이크 없이 메시지로도 대화할 수 있어요.')}
        actions={[{ label: t('확인'), cancel: true, onClick: () => setShowMicHelp(false) }]}
      />
      <CallActionSheet open={showActions} actions={actions} lockedReason={actionsLockedReason} onClose={() => setShowActions(false)} onPick={pickAction} />
      <WardrobeSheet open={showWardrobe} stages={wardrobe} current={activeIndex} onClose={() => setShowWardrobe(false)} onPick={changeStage} />

      <ConfirmDialog
        open={pendingActionPurchase !== null}
        title={pendingActionPurchase
          ? (locale === 'ko-KR' ? `${pendingActionPurchase.label} 해금` : locale === 'ja-JP' ? `${pendingActionPurchase.label}を解放` : locale === 'hi-IN' ? `${pendingActionPurchase.label} अनलॉक करें` : locale === 'es-ES' ? `Desbloquear ${pendingActionPurchase.label}` : `Unlock ${pendingActionPurchase.label}`)
          : t('특별행동 해금')}
        message={pendingActionPurchase
          ? (() => {
              const price = pendingActionPurchase.credit_price ?? 0
              return locale === 'ko-KR'
                ? `${price} 크레딧으로 영구 소장할까요? 한 번 해금하면 다시 차감되지 않아요.`
                : locale === 'ja-JP'
                  ? `${price}クレジットでずっと見られるようにしますか？一度解放すると再び差し引かれません。`
                  : locale === 'hi-IN'
                    ? `${price} क्रेडिट में इसे हमेशा के लिए अनलॉक करें? एक बार अनलॉक करने पर दोबारा क्रेडिट नहीं कटेंगे।` : locale === 'es-ES' ? `¿Desbloquearlo para siempre por ${price} créditos? No se te volverá a cobrar una vez desbloqueado.`
                    : `Unlock it for good for ${price} credits? You won't be charged again once it's unlocked.`
            })()
          : undefined}
        actions={[
          { label: t(purchasingAction ? '처리 중…' : '해금하기'), onClick: () => { void buyPendingAction() } },
          { label: t('취소'), cancel: true, onClick: () => setPendingActionPurchase(null) },
        ]}
      />
      <ConfirmDialog
        open={showActionIdentityPrompt}
        title={t(isGuest ? '로그인이 필요해요' : '본인인증이 필요해요')}
        message={t(isGuest ? '로그인하고 본인인증한 뒤 이용할 수 있어요.' : '이 행동을 보려면 본인인증을 완료해 주세요.')}
        actions={[
          { label: t(isGuest ? '로그인하러 가기' : '본인인증 하러 가기'), onClick: leaveForIdentity },
          { label: t('나중에'), cancel: true, onClick: () => setShowActionIdentityPrompt(false) },
        ]}
      />
      <ConfirmDialog
        open={actionNotice !== null}
        title={t(actionNotice?.title ?? '')}
        message={actionNotice?.message ? t(actionNotice.message) : undefined}
        actions={actionNotice?.recharge ? [
          { label: t('크레딧 충전하기'), onClick: () => { setActionNotice(null); openRecharge('action') } },
          { label: t('나중에'), cancel: true, onClick: () => setActionNotice(null) },
        ] : [
          { label: t('확인'), cancel: true, onClick: () => setActionNotice(null) },
        ]}
      />
      <ConfirmDialog
        open={showConfessConfirm}
        title={locale === 'ko-KR' ? `${name}에게 고백할까요?` : locale === 'ja-JP' ? `${name}に告白しますか？` : locale === 'hi-IN' ? `${name} से अपने दिल की बात कहें?` : locale === 'es-ES' ? `¿Confesarte a ${name}?` : `Confess to ${name}?`}
        message={t('이번 통화에서 한 번만 시도할 수 있어요.')}
        actions={[
          { label: t('고백하기'), onClick: confess },
          ...(!turnsExhausted
            ? [{ label: t('아직이요'), cancel: true, onClick: () => setShowConfessConfirm(false) }]
            : []),
        ]}
      />
      <ConfirmDialog
        open={showLeaveConfirm}
        title={t('통화를 끝낼까요?')}
        message={locale === 'ko-KR' ? '지금 끊으면 이번 도전은 여기서 끝나고, 쓴 도전은 돌아오지 않아요.\n나중에 이어서 하려면 뒤로가기로 나가 주세요.' : locale === 'ja-JP' ? '今通話を切ると今回のチャレンジは終了し、使用した挑戦回数は戻りません。\n後で続けるには「戻る」で退出してください。' : locale === 'hi-IN' ? 'अभी कॉल काटने पर यह चुनौती खत्म हो जाएगी और प्रयास वापस नहीं मिलेगा।\nबाद में जारी रखने के लिए वापस जाएँ बटन से बाहर जाएँ।' : locale === 'es-ES' ? 'Si cuelgas ahora, este desafío termina y el intento no se puede recuperar.\nPara continuar más tarde, sal con el botón de atrás.' : 'Hanging up now ends this challenge, and the attempt cannot be restored.\nTo continue later, leave with the back button instead.'}
        actions={[
          {
            label: t('취소'),
            cancel: true,
            onClick: () => {
              setShowLeaveConfirm(false)
              if (blocker.state === 'blocked') blocker.reset()
            },
          },
          {
            label: t('나가기'),
            destructive: true,
            onClick: () => {
              setShowLeaveConfirm(false)
              leaveWithoutSettling()
            },
          },
        ]}
      />
      <ConfirmDialog
        open={dailyReplyLimitReached && result === null}
        title={t(DAILY_FREE_UNLOCK_LIMIT_TITLE)}
        message={t(DAILY_REPLY_LIMIT_MESSAGE)}
        actions={[
          // 판은 열어 둔 채 나간다(여자친구 자유 통화는 예전대로 닫는다) — 내일 같은 자리에서 잇는다.
          { label: t('통화 종료'), onClick: leaveForLater },
        ]}
      />
      {voiceLanguageBlock && result === null && (() => {
        const target = callLanguageTarget(voiceLanguageBlock.available)
        const message = (target ? t('callLanguage.messageSwitch') : t('callLanguage.message'))
          .replace('{name}', name || t('영상통화'))
          .replace('{lang}', target?.name ?? '')
        return (
          <ConfirmDialog
            open
            title={t('callLanguage.title')}
            message={message}
            actions={[
              ...(target
                ? [{
                    label: switchingCallLanguage ? t('처리 중…') : t('callLanguage.switch').replace('{lang}', target.name),
                    onClick: () => { void switchCallLanguage(target.appLocale) },
                  }]
                : []),
              {
                label: t('나가기'),
                cancel: true,
                onClick: () => {
                  setVoiceLanguageBlock(null)
                  goBackFromCall()
                },
              },
            ]}
          />
        )
      })()}
      <ConfirmDialog
        open={showWrapUpConfirm && !dailyReplyLimitReached}
        title={locale === 'ko-KR' ? '마지막으로 고백할까요?' : locale === 'ja-JP' ? '最後に告白しますか？' : locale === 'hi-IN' ? 'अपने दिल की बात कहने के लिए तैयार हैं?' : locale === 'es-ES' ? '¿Lista tu confesión?' : 'Ready to confess?'}
        message={locale === 'ko-KR' ? `${maxTurns}번의 대화를 모두 사용했어요.\n이제 마음을 전해 보세요.` : locale === 'ja-JP' ? `${maxTurns}回の会話をすべて使いました。\n今こそ気持ちを伝えましょう。` : locale === 'hi-IN' ? `आपने बातचीत के सभी ${maxTurns} मौके इस्तेमाल कर लिए हैं।\nअब अपने दिल की बात कहें।` : locale === 'es-ES' ? `Usaste los ${maxTurns} turnos.\nAhora dile lo que sientes.` : `You've used all ${maxTurns} turns.\nNow tell her how you feel.`}
        actions={[
          { label: t('고백하기'), onClick: confirmWrapUp },
        ]}
      />
      <ConfirmDialog
        open={showGuestConfess}
        title={t('로그인하고 고백할까요?')}
        message={locale === 'ko-KR' ? '고백은 결과가 남는 일이라 계정이 필요해요.\n로그인하면 지금 이 자리에서 이어서 할 수 있어요.' : locale === 'ja-JP' ? '告白の結果を保存するにはアカウントが必要です。\nログインすると、ここから続けられます。' : locale === 'hi-IN' ? 'दिल की बात कहने का परिणाम आपके खाते में सेव होता है।\nयहीं से जारी रखने के लिए लॉग इन करें।' : locale === 'es-ES' ? 'La confesión se guarda en tu cuenta.\nInicia sesión para continuar desde aquí.' : 'A confession is saved to your account.\nSign in to continue from here.'}
        actions={[
          {
            label: t('로그인하러 가기'),
            onClick: leaveForLogin,
          },
          { label: t('나중에'), cancel: true, onClick: () => setShowGuestConfess(false) },
        ]}
      />

      {/* 여자친구 통화 중 크레딧 소진 — 입력·응답을 모두 막고 충전을 권한다(2026-10-21 계약) */}
      {creditExhausted && result === null && (
        <div className="videocall__credit-out" role="alertdialog" aria-modal="true" aria-labelledby="call-credit-out-title">
          <span className="videocall__credit-out-icon"><Icon name="diamond" size={28} filled /></span>
          <h2 id="call-credit-out-title">{t('callCredit.exhaustedTitle')}</h2>
          {perMinuteLabel > 0 && (
            <p className="videocall__credit-out-rate">{t('callCredit.perMinute').replace('{n}', String(perMinuteLabel))}</p>
          )}
          <p>{t('callCredit.exhaustedBody')}</p>
          {creditResume === 'short' && <p className="videocall__credit-out-error" role="alert">{t('callCredit.stillShort')}</p>}
          {creditResume === 'failed' && <p className="videocall__credit-out-error" role="alert">{t('callCredit.resumeFailed')}</p>}
          <div className="videocall__credit-out-actions">
            <button type="button" className="videocall__credit-out-primary" onClick={() => openRecharge('exhausted')}>
              {t('callCredit.recharge')}
            </button>
            <button
              type="button"
              className="videocall__credit-out-end"
              onClick={() => {
                if (isGirlfriend) leaveWithoutSettling()
                else leaveForLater()
              }}
            >
              {t('callCredit.endCall')}
            </button>
          </div>
          <button
            type="button"
            className="videocall__credit-out-retry"
            disabled={creditResume === 'checking'}
            onClick={() => { void resumeAfterCredit() }}
          >
            {t(creditResume === 'checking' ? 'callCredit.checking' : 'callCredit.retry')}
          </button>
        </div>
      )}

      <RechargeSheet
        open={rechargeFor !== null}
        balance={rechargeBalance}
        onClose={() => setRechargeFor(null)}
        onPurchased={() => {
          void memberApi.me().then((profile) => setRechargeBalance(profile.credit_balance)).catch(() => {})
          if (rechargeFor === 'exhausted') void resumeAfterCredit()
          else if (rechargeFor === 'start') void startCallSession()
        }}
      />

      {/* 턴을 다 쓴 뒤 결과가 나오기까지를 덮는 화면 (iOS wrapUpScreen) */}
      {wrappingUp && result === null && (
        <div className="videocall__wrapup">
          <h2>{t('대화가 끝났어요')}</h2>
          <p>{locale === 'ko-KR' ? `${name} 님과의 ${maxTurns}턴을 모두 썼어요.\n마음이 어떻게 움직였는지 확인하러 가요.` : locale === 'ja-JP' ? `${name}との${maxTurns}回の会話をすべて使いました。\n二人の関係がどう変わったか確認しましょう。` : locale === 'hi-IN' ? `आपने ${name} के साथ बातचीत के सभी ${maxTurns} मौके इस्तेमाल कर लिए हैं।\nदेखें कि आपका रिश्ता कैसे बदला।` : locale === 'es-ES' ? `Usaste los ${maxTurns} turnos con ${name}.\nVeamos cómo cambió su relación.` : `You used all ${maxTurns} turns with ${name}.\nLet's see how your relationship changed.`}</p>
          <div className="spinner" />
          <span className="videocall__wrapup-note">{t('결과를 정리하는 중…')}</span>
          <button
            type="button"
            className="videocall__wrapup-later"
            onClick={() => {
              // 정산은 서버가 이어서 끝낸다. 판을 닫지 않아야 다시 들어와 결과를 볼 수 있다.
              setWrappingUp(false)
              leaveForLater()
            }}
          >
            {t('나중에 보기')}
          </button>
        </div>
      )}

      {/* 게스트가 체험 분량을 다 썼을 때 (iOS guestWall) */}
      {guestBlock && (
        <GuestGate
          variant="wall"
          title={locale === 'ko-KR' ? (guestBlock.kind === 'calls' ? '체험 통화를 모두 썼어요' : '여기까지가 체험이에요') : locale === 'ja-JP' ? (guestBlock.kind === 'calls' ? '体験通話をすべて使いました' : '体験はここまでです') : locale === 'hi-IN' ? (guestBlock.kind === 'calls' ? 'आपने सभी ट्रायल कॉल इस्तेमाल कर लिए हैं' : 'ट्रायल यहीं खत्म होता है') : locale === 'es-ES' ? (guestBlock.kind === 'calls' ? 'Usaste todas las llamadas de prueba' : 'Aquí termina la prueba') : (guestBlock.kind === 'calls' ? 'You used all trial calls' : "That's the end of the trial")}
          body={
            guestBlock.kind === 'calls'
              ? (locale === 'ko-KR' ? `게스트는 ${guestBlock.limit}번까지 통화할 수 있어요.\n로그인하면 이어서 대화할 수 있어요.` : locale === 'ja-JP' ? `ゲストは${guestBlock.limit}回まで通話できます。\nログインすると会話を続けられます。` : locale === 'hi-IN' ? `गेस्ट अधिकतम ${guestBlock.limit} कॉल कर सकते हैं।\nबात जारी रखने के लिए लॉग इन करें।` : locale === 'es-ES' ? `Los invitados pueden hacer hasta ${guestBlock.limit} llamadas.\nInicia sesión para seguir hablando.` : `Guests can make up to ${guestBlock.limit} calls.\nSign in to continue talking.`)
              : (locale === 'ko-KR' ? '로그인하면 이어서 대화하고 고백할 수 있어요.' : locale === 'ja-JP' ? 'ログインすると会話を続けて告白できます。' : locale === 'hi-IN' ? 'बात जारी रखने और दिल की बात कहने के लिए लॉग इन करें।' : locale === 'es-ES' ? 'Inicia sesión para seguir hablando y confesarte.' : 'Sign in to continue talking and confess.')
          }
          onLogin={leaveForLogin}
          secondary={{
            label: t('돌아가기'),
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
          profilePhotoUrl={profilePhotoUrl}
          stage={completedStage ?? activeIndex ?? 0}
          onRetry={restart}
          onNextStage={goNextStage}
          onProfile={() => navigate(`/characters/${characterId}`)}
          onClose={() => goBackFromCall()}
        />
      )}


    </div>
  )
}

/** 자막 버블 — 이름(위) + 본문(아래, 4줄 한계). 자막을 눌러도 화살표와 같은 일을 한다. */
function SubtitleBubble({ message, name, onTap }: { message: CallMessage; name: string; onTap: () => void }) {
  const { t } = useLocale()
  return (
    <button type="button" className="videocall__bubble" onClick={onTap}>
      <span className={`videocall__bubble-who${message.fromMe ? ' is-mine' : ''}`}>{message.fromMe ? t('나') : name}</span>
      <span className="videocall__bubble-text">
        <span>{message.text}</span>
      </span>
    </button>
  )
}

const PAST_CALL_DIVIDER_ID = -3

/** 듣기가 끝난 뒤 확정 전사를 기다리며 "이렇게 들었어요"를 붙들어 두는 최대 시간. */

function mapPastCallMessages(rows: ConversationMessage[], excludingCallID: number, t: (key: string) => string): CallMessage[] {
  let nextID = -100
  const mapped: CallMessage[] = []
  for (const row of rows) {
    if (row.call_id == null || row.call_id === excludingCallID) continue
    if (row.message_type === 'photo' || row.photo) continue

    if (row.message_type === 'call_start' || row.message_type === 'call_end') {
      mapped.push({ id: nextID, fromMe: false, text: markerText(row, t), kind: 'divider', turnKey: -1 })
      nextID -= 1
      continue
    }

    const content = row.content?.trim()
    if (!content) continue
    const fromMe = row.role === 'member' || row.role === 'user'
    mapped.push({ id: nextID, fromMe, text: content, kind: 'call', turnKey: -1 })
    nextID -= 1
  }
  return mapped
}

function markerText(row: ConversationMessage, t: (key: string) => string): string {
  const label = t(row.message_type === 'call_end' ? '통화 종료' : '통화 시작')
  if (!row.created_at) return label
  const date = new Date(row.created_at)
  if (Number.isNaN(date.getTime())) return label
  const hh = String(date.getHours()).padStart(2, '0')
  const mm = String(date.getMinutes()).padStart(2, '0')
  return `${hh}:${mm} ${label}`
}

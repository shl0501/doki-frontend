import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { useNavigate, useParams, useSearchParams } from 'react-router-dom'
import { Icon } from '../../components/Icon'
import { CallActionSheet } from '../../call/CallActionSheet'
import { CallResultView, type CallOutcome } from '../../call/CallResultView'
import { WardrobeSheet } from '../../call/WardrobeSheet'
import { CallVideoStage } from '../../call/media/CallVideoStage'
import { callMediaCache } from '../../call/media/callMediaCache'
import { RtcVoiceSession } from '../../call/rtc/rtcVoiceSession'
import { SpeechActivity } from '../../call/rtc/speechActivity'
import { peekAudioContext } from '../../call/rtc/audioContext'
import { useCallTurn } from '../../call/useCallTurn'
import { callApi } from '../../api/callApi'
import { characterApi } from '../../api/characterApi'
import type { CallAction, CallClips, CallStageOption } from '../../api/types'
import {
  ACTION_PLAY_DELAY_MS,
  CONFESS_AFTER_TURNS,
  GIRLFRIEND_STAGE,
  MAX_TURNS,
  STAGE_NAMES,
  TURN_RESULT_DELAY_MS,
} from '../../config/constants'
import { allCallStages } from '../../domain/callStage'
import { missionObjective } from '../../domain/callMission'
import { useStageStore } from '../../stores/stageStore'
import './VideoCallPage.css'

/**
 * 영상통화. iOS `VideoCallView` 대응 — 이 앱에서 가장 많은 것이 동시에 도는 화면이다.
 *
 * ## 마운트 때 하는 일 (모두 병렬)
 *  - 포스터·클립·행동 로드 (+ 여자친구면 옷장 목록과 다른 단계 대기 영상 프리페치)
 *  - `voice.connect()` — 회선을 미리 연다. 첫 답변이 올 때 열기 시작하면 그만큼 늦다.
 *  - `POST /conversations/{id}/calls` — 이번 판이 몇 단계에 도전하는지 서버가 박아 둔다.
 *    실패해도 통화는 계속된다(단계만 안 오른다).
 *
 * ## 언마운트 때 하는 일
 *  speechActivity detach · 타이머 clear · voice.close(+DELETE session) · AudioContext close.
 *  탭을 닫는 경우는 `pagehide` 에서 `keepalive` DELETE 로 보낸다.
 *
 * ## 마이크 버튼과 "말하는 중" 배지
 *  iOS 와 같은 **장식용 토글**이다 — 수신 전용 통화라 진짜 마이크는 없다.
 *  발화 감지(SpeechActivity)는 화면 요소가 아니라 클립 컷 타이밍에만 쓴다.
 */
export default function VideoCallPage() {
  const { characterId = '' } = useParams()
  const [searchParams] = useSearchParams()
  const navigate = useNavigate()
  const numericId = Number.parseInt(characterId, 10)
  const stageIndex = Number.parseInt(searchParams.get('stage') ?? '', 10) || null
  /** 여자친구 직행(픽커 생략) 여부. 뒤로가기 깊이가 달라진다. */
  const isDirect = searchParams.get('direct') === '1'

  /**
   * 통화를 끝내면 **픽커 이전 화면**으로 돌아간다(iOS `videoCallReturnScreen` 재현).
   *
   * connecting → video 가 replace 라 history 는 [원래 화면, 픽커, 통화]다. 그래서 -2.
   * 여자친구 직행은 픽커를 건너뛰어 [원래 화면, 통화]라 -1 이다. 이 주소로 새로고침해
   * 들어오면 뒤에 아무것도 없다 — 그때는 앱 밖으로 나가지 않게 통화 탭으로 보낸다.
   */
  const goBackFromCall = useCallback(() => {
    const depth = (window.history.state as { idx?: number } | null)?.idx ?? 0
    const need = isDirect ? 1 : 2
    if (depth >= need) navigate(-need)
    else navigate('/chat', { replace: true })
  }, [isDirect, navigate])

  const applyStage = useStageStore((state) => state.applyOne)
  const memberStage = useStageStore((state) => {
    const value = state.stages[characterId]
    return value !== undefined && value > 0 ? value : null
  })
  const isGirlfriend = memberStage === GIRLFRIEND_STAGE

  /* --------------------------- 실시간 계층 --------------------------- */

  // 한 통화에 하나. key 로 페이지가 리마운트되므로 여기서 만들어도 통화마다 새것이다.
  const voice = useMemo(() => new RtcVoiceSession(), [])
  const speech = useMemo(() => new SpeechActivity(), [])

  const [isConnected, setIsConnected] = useState(false)
  /** 장식용 마이크 토글(iOS 패리티). 켜면 "말하는 중" 배지가 뜬다. */
  const [isSpeaking, setIsSpeaking] = useState(false)

  /* ------------------------------ 상태 ------------------------------ */

  const [name, setName] = useState('')
  const [posterUrl, setPosterUrl] = useState<string | null>(null)
  const [clips, setClips] = useState<CallClips | null>(null)
  const [actions, setActions] = useState<CallAction[]>([])
  const [mood, setMood] = useState('good')
  const [cacheGeneration, setCacheGeneration] = useState(0)
  const [showSubtitle, setShowSubtitle] = useState(true)
  const [showActions, setShowActions] = useState(false)
  const [input, setInput] = useState('')
  const [didConfess, setDidConfess] = useState(false)
  const [showConfessConfirm, setShowConfessConfirm] = useState(false)
  const [result, setResult] = useState<CallOutcome | null>(null)
  const [callState, setCallState] = useState<'starting' | 'ready' | 'error'>('starting')
  const [callError, setCallError] = useState<'start' | 'finish' | null>(null)
  const [isFinishing, setIsFinishing] = useState(false)
  /** 서버가 준 결말 영상. 캐릭터·단계마다 다르므로 번들 영상보다 이쪽이 우선이다. */
  const [resultVideoUrl, setResultVideoUrl] = useState<string | null>(null)

  /** 통화 중에 갈아입은 단계. null 이면 아직 시작값 그대로다. */
  const [liveStage, setLiveStage] = useState<number | null>(null)
  const activeStage = liveStage ?? stageIndex
  /** 갈아입을 수 있는 단계들(서버가 세트 있는 것만 골라 준다)과 그 미리보기. */
  const [wardrobe, setWardrobe] = useState<CallStageOption[]>([])
  const [showWardrobe, setShowWardrobe] = useState(false)

  const callId = useRef<number | null>(null)
  const startingCall = useRef(false)
  const timers = useRef<number[]>([])
  /** 판정을 받는 중. 답이 오기 전에 두 번 끝내지 않게 잠근다. */
  const finishing = useRef(false)
  const resultRef = useRef<CallOutcome | null>(null)
  const didConfessRef = useRef(false)
  const usedTurnsRef = useRef(0)
  const finishRef = useRef<(guess: boolean) => void>(() => {})

  /**
   * 통화 세션이 준비돼야 메시지와 고백을 연다. ref 가 React 개발 모드의 effect
   * 재실행도 같은 요청 하나로 합친다.
   */
  const startCallSession = useCallback(() => {
    if (startingCall.current || callId.current !== null) return
    startingCall.current = true
    setCallState('starting')
    setCallError(null)
    void callApi
      .start(numericId)
      .then((session) => {
        callId.current = session.call_id
        setCallState('ready')
      })
      .catch(() => {
        setCallState('error')
        setCallError('start')
      })
      .finally(() => {
        startingCall.current = false
      })
  }, [numericId])

  useEffect(() => {
    resultRef.current = result
  }, [result])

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
   * 마지막 턴의 답까지 화면에 붙으면 판정으로 넘어간다 — iOS `finishIfTurnsExhausted`.
   * 마지막 대사를 읽을 틈(2.2초)을 준다. 답이 뜨자마자 결과로 덮으면 무슨 말을
   * 들었는지 모른 채 통화가 끝난다.
   */
  const onReplyLanded = useCallback(() => {
    if (resultRef.current !== null || finishing.current || didConfessRef.current) return
    if (isGirlfriend) return
    if (usedTurnsRef.current < MAX_TURNS) return
    const id = window.setTimeout(() => finishRef.current(false), TURN_RESULT_DELAY_MS)
    timers.current.push(id)
  }, [isGirlfriend])

  const turn = useCallTurn({
    characterId: numericId,
    stage: activeStage,
    voice,
    speech,
    onMoodChange,
    onReplyLanded,
  })

  useEffect(() => {
    usedTurnsRef.current = turn.usedTurns
  }, [turn.usedTurns])

  /* ------------------------------ 마운트 ------------------------------ */

  useEffect(() => {
    const dispose = voice.subscribe((state) => setIsConnected(state === 'connected'))
    return dispose
  }, [voice])

  useEffect(() => {
    // 회선이 열리면 Analyser 가 생긴다. 그때 물려 준다.
    if (!isConnected) return
    speech.attach(voice.analyserNode, voice.clientId)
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

    // 포스터를 먼저 깔아 첫 프레임 전까지 검은 화면이 없게 한다.
    // 여자친구면 같은 응답으로 옷장 목록까지 챙긴다(iOS loadWardrobe).
    void characterApi
      .profile(numericId, controller.signal)
      .then((detail) => {
        setName(detail.name ?? '')
        setPosterUrl(detail.profile_photo_url)
        const stages = detail.stages ?? []
        if (stages.length > 0) {
          setWardrobe(stages)
        } else if (detail.available_stages && detail.available_stages.length > 0) {
          // 구버전 응답(목록만)이면 번호로 채워 둔다.
          setWardrobe(
            detail.available_stages.map((index) => ({
              index,
              label: `${index}단계`,
              kind: 'relationship',
              unlocked: true,
              preview_url: detail.stage_preview_urls?.[String(index)] ?? null,
              photo_url: null,
              story: null,
            })),
          )
        }
      })
      .catch(() => {})

    // 앞 화면에서 고른 단계의 세트로 통화한다.
    void callApi
      .clips(numericId, stageIndex, controller.signal)
      .then((loaded) => {
        setClips(loaded)
        const idle = loaded.idle?.good ?? Object.values(loaded.idle ?? {}).flat()
        callMediaCache.prefetch(idle.map((clip) => clip.url))
        // 말하기 클립은 감정이 안 잡히는 턴마다 쓰는 기본 연출이다. 지금 받아 두면
        // 그 턴에 내려받기 없이 바로 뜬다.
        callMediaCache.prefetch((loaded.speaking ?? []).map((clip) => clip.url))
      })
      .catch(() => {})

    // 행동 영상도 버튼을 누르는 즉시 떠야 하므로 미리 받아 둔다.
    void callApi
      .actions(numericId, stageIndex, controller.signal)
      .then((loaded) => {
        setActions(loaded)
        callMediaCache.prefetch(loaded.map((action) => action.url))
      })
      .catch(() => {})

    // 회선을 미리 연다.
    void voice.connect()

    // 통화가 곧 미션이다. 시작을 서버에 남겨야 끝날 때 단계를 올릴 수 있다.
    startCallSession()

    return () => controller.abort()
  }, [numericId, stageIndex, startCallSession, voice])

  /**
   * 여자친구면 다른 열린 단계의 대기 영상을 한 편씩 미리 받아 둔다(iOS
   * `prefetchWardrobeIdles`). 갈아입기는 **대기 영상이 손에 있어야** 즉시 바뀐다 —
   * 단계당 한 편(약 7MB)이라 비용이 작다.
   */
  useEffect(() => {
    if (!isGirlfriend || wardrobe.length === 0 || !Number.isFinite(numericId)) return
    const others = wardrobe.filter(
      (option) => (option.unlocked ?? true) && option.index !== activeStage,
    )
    for (const option of others) {
      void callApi
        .clips(numericId, option.index)
        .then((loaded) => {
          const first = loaded.idle?.good?.[0]?.url
          if (first) callMediaCache.prefetch([first])
        })
        .catch(() => {})
    }
    // activeStage 는 의도적으로 뺀다 — 시작 시 1회면 충분하고, 갈아입을 때마다
    // 전 단계를 다시 받을 이유가 없다.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [isGirlfriend, wardrobe, numericId])

  /* ------------------------------ 정리 ------------------------------ */

  useEffect(() => {
    const onPageHide = () => {
      // 탭이 닫히는 중에는 일반 fetch 가 죽는다. keepalive 로 DELETE 를 밀어 넣는다.
      voice.close({ keepalive: true })
    }
    window.addEventListener('pagehide', onPageHide)

    return () => {
      window.removeEventListener('pagehide', onPageHide)
      for (const id of timers.current) window.clearTimeout(id)
      timers.current = []
      voice.close()
      void peekAudioContext()?.close()
    }
  }, [voice])

  /* ------------------------------ 파생 ------------------------------ */

  const usedTurns = turn.usedTurns
  const remainingTurns = Math.max(MAX_TURNS - usedTurns, 0)
  /** 10턴을 다 썼는가. 여자친구는 미션이 아니라 그냥 통화라 턴 개념이 없다. */
  const turnsExhausted = !isGirlfriend && usedTurns >= MAX_TURNS
  const canConfess =
    callState === 'ready' &&
    !isFinishing &&
    !isGirlfriend &&
    !didConfess &&
    usedTurns >= CONFESS_AFTER_TURNS &&
    remainingTurns > 0
  const canSend =
    callState === 'ready' &&
    !isFinishing &&
    !didConfess &&
    input.trim().length > 0 &&
    !turn.isSending &&
    !turnsExhausted

  const stageName = useMemo(() => {
    if (activeStage === null) return null
    return allCallStages(memberStage).find((item) => item.index === activeStage)?.name ?? null
  }, [activeStage, memberStage])

  /** 이번 통화를 깨면 이어질 단계. 마지막 단계였다면 넘어갈 곳이 없다. */
  const nextStage = useMemo(() => {
    const current = activeStage ?? memberStage ?? 1
    return allCallStages(memberStage).find((item) => item.index === current + 1) ?? null
  }, [activeStage, memberStage])

  const missionStage = memberStage ?? 1
  const idleUrls = useMemo(() => {
    void cacheGeneration
    const pool = clips?.idle?.[mood] ?? []
    const resolved = pool.length > 0 ? pool : Object.values(clips?.idle ?? {}).flat()
    return resolved.map((clip) => callMediaCache.playbackUrl(clip.url))
  }, [clips, mood, cacheGeneration])

  const latest = turn.messages[turn.messages.length - 1] ?? null

  /** 갈아입기 버튼 — 여자친구이고 고를 게 둘 이상일 때만(iOS 규칙 그대로). */
  const showsWardrobeButton =
    isGirlfriend && wardrobe.filter((option) => option.unlocked ?? true).length > 1

  /* ------------------------------ 동작 ------------------------------ */

  /**
   * 통화를 끝내고 결과 화면으로 넘어간다 — iOS `finishConversation`.
   *
   * 판정은 서버 몫이다. 앱이 아는 건 고백했는지뿐이고(guess), chat-svc 가 run 을
   * finalize 하면서 성패를 확정해 `mission_cleared` 로 돌려준다. 앱의 추측은 서버가
   * 아무 말도 안 할 때(구 응답·오프라인)만 쓴다. 정산이 준 마지막 대사(final_dialogue)와
   * 결과 영상(result_video_url)도 여기서 받는다.
   */
  const finishConversation = useCallback(
    (guess: boolean) => {
      if (resultRef.current !== null || finishing.current) return
      finishing.current = true
      setIsFinishing(true)
      setCallError(null)

      const settle = (cleared: boolean) => {
        setResult(cleared ? 'success' : 'fail')
        finishing.current = false
        setIsFinishing(false)
      }

      const id = callId.current
      if (id === null) {
        finishing.current = false
        setIsFinishing(false)
        setCallState('error')
        setCallError('start')
        return
      }

      void callApi
        .end(id, guess)
        .then((outcome) => {
          const cleared = outcome.mission_cleared ?? guess
          if (outcome.final_dialogue && outcome.final_dialogue.length > 0) {
            turn.appendReply(outcome.final_dialogue)
          }
          if (outcome.stage !== null && outcome.stage !== undefined) {
            applyStage(characterId, outcome.stage)
          }
          setResultVideoUrl(outcome.result_video_url ?? null)
          callId.current = null
          settle(cleared)
        })
        .catch(() => {
          // 같은 id 를 보존한다. 응답만 유실됐어도 종료 API 가 멱등이라 안전하게 재시도된다.
          finishing.current = false
          setIsFinishing(false)
          setCallError('finish')
        })
    },
    [applyStage, characterId, turn],
  )

  useEffect(() => {
    finishRef.current = finishConversation
  }, [finishConversation])

  /**
   * 고백 — 채팅 라인을 보내지 않는다(iOS 현행). chat-svc 는 자유 텍스트로는 챕터를
   * 끝내지 않는다 — 종료 API 가 저쪽 finalize 를 불러 성패를 받고, 캐릭터의 마지막
   * 대사(수락·거절)도 거기서 온다.
   */
  const confess = useCallback(() => {
    if (!canConfess) return
    setShowConfessConfirm(false)
    setDidConfess(true)
    didConfessRef.current = true
    finishConversation(true)
  }, [canConfess, finishConversation])

  const send = useCallback(() => {
    if (!canSend) return
    const text = input
    setInput('')
    void turn.send(text)
  }, [canSend, input, turn])

  /** 재도전 — 턴과 고백 기록을 비우고 새 통화 세션으로 처음부터 다시 한다. */
  const restart = useCallback(() => {
    callId.current = null
    resultRef.current = null
    finishing.current = false
    setIsFinishing(false)
    setCallError(null)
    setResult(null)
    setResultVideoUrl(null)
    setDidConfess(false)
    didConfessRef.current = false
    setInput('')
    turn.reset()
    startCallSession()
  }, [startCallSession, turn])

  /** 성공 — 다음 단계로 통화를 새로 건다(iOS onNextStage → beginConnecting). */
  const goNextStage = useCallback(() => {
    if (!nextStage) return
    navigate(`/call/${characterId}/connecting?stage=${nextStage.index}`, { replace: true })
  }, [characterId, navigate, nextStage])

  /**
   * 통화 중에 세트를 갈아입는다 — iOS `changeStage`.
   *
   * **파일이 손에 들어온 뒤에 갈아 끼운다.** 세트를 먼저 물리면 플레이어가 캐시에 없는
   * 원격 주소를 잡아 스트리밍으로 돌기 시작하는데, 그게 몇 초씩 버벅여 "느리다"로
   * 보인다. 시작할 때 옷장 대기 영상을 미리 받아 두므로 대개 기다림이 0 이다.
   *
   * 보너스 스테이지(1..3 밖) 카드는 no-op 이다 — iOS 도 `CallStage.all`(1..3)에서
   * 못 찾아 같은 동작이라 버그까지 맞췄다.
   */
  const changeStage = useCallback(
    (index: number) => {
      setShowWardrobe(false)
      if (index === activeStage || !Number.isFinite(numericId)) return
      const next = allCallStages(memberStage).find((item) => item.index === index)
      if (!next) return

      setLiveStage(index)
      void (async () => {
        let loaded: CallClips
        try {
          loaded = await callApi.clips(numericId, index)
        } catch {
          return
        }
        const idles = (loaded.idle?.good ?? []).map((clip) => clip.url).filter(Boolean)
        if (idles[0]) {
          // 못 받으면 3초에 포기하고 스트리밍으로라도 넘어간다 — 영영 안 바뀌는 것보다 낫다.
          await callMediaCache.localUrl(idles[0], 3000)
        }
        setClips(loaded)
        setMood('good')
        setCacheGeneration((v) => v + 1)

        // 곧 쓸 것들 먼저, 행동 목록도 단계마다 다르므로 같이 새로 받는다.
        callMediaCache.prefetch([
          ...(loaded.speaking ?? []).map((clip) => clip.url),
          ...idles.slice(1),
        ])
        const acts = await callApi.actions(numericId, index).catch(() => [] as CallAction[])
        setActions(acts)
        callMediaCache.prefetch(acts.map((action) => action.url))
      })()
    },
    [activeStage, memberStage, numericId],
  )

  const pickAction = useCallback(
    (action: CallAction) => {
      // 시트부터 내리고, 다 내려간 뒤에 튼다 — 같은 프레임에서 재생을 시작하면
      // 카드들이 물고 있는 플레이어 위에 새 재생이 겹쳐 내려가는 애니메이션이 밀린다.
      setShowActions(false)
      const id = window.setTimeout(() => turn.playActionClip(action.url), ACTION_PLAY_DELAY_MS)
      timers.current.push(id)
    },
    [turn],
  )

  /* ------------------------------ 렌더 ------------------------------ */

  return (
    <div className="videocall" data-theme="dark">
      <CallVideoStage
        posterUrl={posterUrl}
        idleUrls={idleUrls}
        overlayUrl={turn.overlay?.url ?? null}
        overlayPlaying={turn.overlay?.playing ?? false}
        overlayRate={turn.overlay?.rate ?? 1}
        // 클립 파일에 오디오 트랙이 실려 있다. 소리는 WebRTC(TTS) 한 갈래만 내야 하므로
        // 대기·오버레이 영상은 항상 무음이다 — 켜 두면 TTS 위에 클립 소리가 겹친다.
        muted
        onOverlayEnded={turn.handleOverlayEnded}
      />

      <div className="videocall__top-scrim" />

      <header className="videocall__header">
        <button
          type="button"
          className="videocall__round"
          aria-label="뒤로"
          onClick={() => goBackFromCall()}
        >
          <Icon name="chevron_left" size={16} bold />
        </button>

        <div className="spacer" />

        {isGirlfriend ? (
          // 이미 여자친구다. 단계도 미션도 끝난 얘기라 이름만 남긴다.
          <span className="videocall__name truncate">{name}</span>
        ) : (
          <div className="videocall__mission">
            <div className="videocall__mission-bar">
              <span className="videocall__stage-badge">
                STAGE {Math.min(missionStage, STAGE_NAMES.length)}
              </span>
              <span className="videocall__objective truncate">
                {missionObjective(missionStage)}
              </span>
            </div>
            <div className={`videocall__turns${remainingTurns <= 3 ? ' is-warning' : ''}`}>
              <strong>
                {Math.min(usedTurns, MAX_TURNS)}/{MAX_TURNS}턴
              </strong>
              <span>
                {remainingTurns > 0 ? `· ${remainingTurns}번 뒤 결과를 봅니다` : '· 결과를 볼 차례예요'}
              </span>
            </div>
            {stageName && <span className="videocall__stage-name truncate">{stageName}</span>}
          </div>
        )}

        <div className="spacer" />

        {!isGirlfriend && (
          <button
            type="button"
            className={`videocall__confess${canConfess ? ' is-on' : ''}`}
            disabled={!canConfess}
            onClick={() => setShowConfessConfirm(true)}
          >
            <Icon name="favorite" size={11} filled bold />
            고백하기
          </button>
        )}
      </header>

      <div className="videocall__bottom">
        {showSubtitle && latest && (
          <div className="videocall__subtitle" key={latest.id}>
            <span
              className="videocall__subtitle-who"
              style={{ color: latest.fromMe ? 'var(--call-green)' : '#fff' }}
            >
              {latest.fromMe ? '나' : name}
            </span>
            <span className="videocall__subtitle-colon">:</span>
            <span className="videocall__subtitle-text">{latest.text}</span>
          </div>
        )}

        {isSpeaking && (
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
          {/* 장식용 마이크 토글(iOS 패리티) — 수신 전용 통화라 진짜 마이크는 없다. */}
          <button
            type="button"
            className={`videocall__round videocall__round--lg${isSpeaking ? ' is-on' : ''}`}
            aria-label={isSpeaking ? '마이크 끄기' : '마이크 켜기'}
            onClick={() => setIsSpeaking((value) => !value)}
          >
            <Icon name={isSpeaking ? 'mic' : 'mic_off'} size={16} filled bold />
          </button>
          <button
            type="button"
            className="videocall__round videocall__round--lg"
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

          <textarea
            className="videocall__input"
            value={input}
            rows={1}
            disabled={turnsExhausted}
            placeholder={turnsExhausted ? '10턴을 모두 썼어요 · 고백만 남았어요' : '메시지 입력...'}
            onChange={(event) => setInput(event.target.value)}
            onKeyDown={(event) => {
              if (event.key === 'Enter' && !event.shiftKey && !event.nativeEvent.isComposing) {
                event.preventDefault()
                send()
              }
            }}
          />

          <button
            type="button"
            className={`videocall__send${canSend ? ' is-on' : ''}`}
            aria-label="보내기"
            disabled={!canSend}
            onClick={send}
          >
            {turn.isSending ? <div className="spinner" /> : <Icon name="arrow_upward" size={14} bold />}
          </button>
        </div>
      </div>

      <CallActionSheet
        open={showActions}
        actions={actions}
        onClose={() => setShowActions(false)}
        onPick={pickAction}
      />

      <WardrobeSheet
        open={showWardrobe}
        stages={wardrobe}
        current={activeStage}
        onClose={() => setShowWardrobe(false)}
        onPick={changeStage}
      />

      {showConfessConfirm && (
        <div className="videocall__dialog-root">
          <button
            type="button"
            className="videocall__dialog-scrim"
            aria-label="취소"
            onClick={() => setShowConfessConfirm(false)}
          />
          <div className="videocall__dialog" role="dialog" aria-modal="true">
            <h2>{name}에게 고백할까요?</h2>
            <p>이번 통화에서 한 번만 시도할 수 있어요.</p>
            <button type="button" className="videocall__dialog-primary" onClick={confess}>
              고백하기
            </button>
            <button
              type="button"
              className="videocall__dialog-ghost"
              onClick={() => setShowConfessConfirm(false)}
            >
              아직이요
            </button>
          </div>
        </div>
      )}

      {result !== null && (
        <CallResultView
          outcome={result}
          videoUrl={resultVideoUrl}
          characterName={name}
          stage={memberStage ?? 0}
          nextStageName={nextStage?.name ?? null}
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

      {callError && (
        <div className="videocall__error" role="alert">
          <span>
            {callError === 'start'
              ? '통화를 시작하지 못했어요. 다시 시도해 주세요.'
              : '결과 저장에 실패했어요. 다시 시도하면 같은 통화를 안전하게 정산합니다.'}
          </span>
          <button
            type="button"
            onClick={() => {
              if (callError === 'start') startCallSession()
              else finishConversation(didConfessRef.current)
            }}
          >
            다시 시도
          </button>
        </div>
      )}
    </div>
  )
}

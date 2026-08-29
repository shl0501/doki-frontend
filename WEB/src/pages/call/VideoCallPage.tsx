import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { useNavigate, useParams, useSearchParams } from 'react-router-dom'
import { Icon } from '../../components/Icon'
import { CallActionSheet } from '../../call/CallActionSheet'
import { CallResultView, type CallOutcome } from '../../call/CallResultView'
import { CallVideoStage } from '../../call/media/CallVideoStage'
import { callMediaCache } from '../../call/media/callMediaCache'
import { RtcVoiceSession } from '../../call/rtc/rtcVoiceSession'
import { SpeechActivity } from '../../call/rtc/speechActivity'
import { peekAudioContext } from '../../call/rtc/audioContext'
import { useCallTurn } from '../../call/useCallTurn'
import { callApi } from '../../api/callApi'
import { characterApi } from '../../api/characterApi'
import type { CallAction, CallClips } from '../../api/types'
import {
  ACTION_PLAY_DELAY_MS,
  CONFESS_AFTER_TURNS,
  CONFESS_LINE,
  GIRLFRIEND_STAGE,
  MAX_TURNS,
  STAGE_NAMES,
} from '../../config/constants'
import { allCallStages } from '../../domain/callStage'
import { missionObjective } from '../../domain/callMission'
import { useStageStore } from '../../stores/stageStore'
import './VideoCallPage.css'

/**
 * 영상통화. iOS `VideoCallView` 대응 — 이 앱에서 가장 많은 것이 동시에 도는 화면이다.
 *
 * ## 마운트 때 하는 일 (모두 병렬)
 *  - 포스터·클립·행동 로드
 *  - `voice.connect()` — 회선을 미리 연다. 첫 답변이 올 때 열기 시작하면 그만큼 늦다.
 *  - `POST /conversations/{id}/calls` — 이번 판이 몇 단계에 도전하는지 서버가 박아 둔다.
 *    실패해도 통화는 계속된다(단계만 안 오른다).
 *
 * ## 언마운트 때 하는 일
 *  speechActivity detach · 타이머 clear · voice.close(+DELETE session) · AudioContext close.
 *  탭을 닫는 경우는 `pagehide` 에서 `keepalive` DELETE 로 보낸다 — 일반 fetch 는
 *  언로드 중에 죽는다.
 *
 * ## iOS 와 다른 점 (의도한 것)
 *  - **"말하는 중" 배지가 실제 소리를 따른다.** iOS 는 마이크 버튼으로 켜고 끄는
 *    수동 토글이었다. 브라우저는 원격 스트림의 RMS 를 직접 잴 수 있어서, 그 신호를
 *    그대로 배지에 물렸다(클립 엔진이 쓰는 신호와 같은 것이다).
 *  - 그 자리의 버튼은 **소리 끄기**가 됐다. 수신 전용 통화라 마이크 버튼이 할 일이 없다.
 */
export default function VideoCallPage() {
  const { characterId = '' } = useParams()
  const [searchParams] = useSearchParams()
  const navigate = useNavigate()
  const numericId = Number.parseInt(characterId, 10)
  const stageIndex = Number.parseInt(searchParams.get('stage') ?? '', 10) || null

  /**
   * 통화를 끝내면 **픽커 이전 화면**으로 돌아간다(iOS `videoCallReturnScreen` 재현).
   *
   * connecting → video 가 replace 라 history 는 [원래 화면, 픽커, 통화] 다. 그래서 -2 다.
   * 다만 이 주소로 새로고침해 들어오면 뒤에 아무것도 없다 — 그때는 앱 밖으로 나가지 않게
   * 통화 탭으로 보낸다. (react-router 가 history.state.idx 에 깊이를 적어 둔다.)
   */
  const goBackFromCall = useCallback(() => {
    const depth = (window.history.state as { idx?: number } | null)?.idx ?? 0
    if (depth >= 2) navigate(-2)
    else navigate('/chat', { replace: true })
  }, [navigate])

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
  const [isSpeaking, setIsSpeaking] = useState(false)

  /* ------------------------------ 상태 ------------------------------ */

  const [name, setName] = useState('')
  const [posterUrl, setPosterUrl] = useState<string | null>(null)
  const [clips, setClips] = useState<CallClips | null>(null)
  const [actions, setActions] = useState<CallAction[]>([])
  const [mood, setMood] = useState('good')
  const [cacheGeneration, setCacheGeneration] = useState(0)
  const [muted, setMuted] = useState(false)
  const [showSubtitle, setShowSubtitle] = useState(true)
  const [showActions, setShowActions] = useState(false)
  const [input, setInput] = useState('')
  const [didConfess, setDidConfess] = useState(false)
  const [showConfessConfirm, setShowConfessConfirm] = useState(false)
  const [result, setResult] = useState<CallOutcome | null>(null)

  const callId = useRef<number | null>(null)
  const timers = useRef<number[]>([])

  /* ---------------------- 무드 전환 → idle 프리페치 ---------------------- */

  /**
   * 좋은 클립 뒤엔 좋은 idle, 나쁜 클립 뒤엔 나쁜 idle 로 잇는다.
   * 부수효과(프리페치)를 상태 updater 안에 넣지 않는다 — StrictMode 가 updater 를
   * 두 번 부르면 같은 파일을 두 번 받는다.
   */
  const onMoodChange = useCallback(
    (next: string) => {
      setMood(next)
      const pool = clips?.idle?.[next] ?? []
      callMediaCache.prefetch(pool.map((clip) => clip.url).filter(Boolean))
    },
    [clips],
  )

  const turn = useCallTurn({
    characterId: numericId,
    stage: stageIndex,
    voice,
    speech,
    onMoodChange,
  })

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
    const dispose = speech.onTransition(setIsSpeaking)
    return () => {
      dispose()
      speech.detach()
    }
  }, [speech])

  useEffect(() => callMediaCache.onChange(() => setCacheGeneration((v) => v + 1)), [])

  useEffect(() => {
    if (!Number.isFinite(numericId)) return
    const controller = new AbortController()

    // 포스터를 먼저 깔아 첫 프레임 전까지 검은 화면이 없게 한다.
    void characterApi
      .profile(numericId, controller.signal)
      .then((detail) => {
        setName(detail.name ?? '')
        setPosterUrl(detail.profile_photo_url)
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
    void callApi
      .start(numericId)
      .then((session) => {
        callId.current = session.call_id
      })
      .catch(() => {
        /* 시작이 안 남으면 단계가 안 오른다. 통화 자체는 계속한다. */
      })

    return () => controller.abort()
  }, [numericId, stageIndex, voice])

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
    !isGirlfriend && !didConfess && usedTurns >= CONFESS_AFTER_TURNS && remainingTurns > 0
  const canSend = input.trim().length > 0 && !turn.isSending && !turnsExhausted

  const stageName = useMemo(() => {
    if (stageIndex === null) return null
    return allCallStages(memberStage).find((item) => item.index === stageIndex)?.name ?? null
  }, [stageIndex, memberStage])

  const missionStage = memberStage ?? 1
  const idleUrls = useMemo(() => {
    void cacheGeneration
    const pool = clips?.idle?.[mood] ?? []
    const resolved = pool.length > 0 ? pool : Object.values(clips?.idle ?? {}).flat()
    return resolved.map((clip) => callMediaCache.playbackUrl(clip.url))
  }, [clips, mood, cacheGeneration])

  const latest = turn.messages[turn.messages.length - 1] ?? null

  /* ------------------------------ 동작 ------------------------------ */

  useEffect(() => {
    voice.setMuted(muted)
  }, [muted, voice])

  /**
   * 통화를 끝내고 결과 화면으로 넘어간다.
   *
   * 성패 기준은 아직 서버가 정하지 않는다(ADR-0015). 지금은 **고백했는지**로 가른다 —
   * 이 화면에서 사용자가 하는 유일한 미션 행동이라서다.
   */
  const finishConversation = useCallback(
    (cleared: boolean) => {
      if (result !== null) return
      setResult(cleared ? 'success' : 'fail')

      const id = callId.current
      if (id === null) return
      callId.current = null
      void callApi
        .end(id, cleared)
        .then((outcome) => {
          // 서버가 단계를 올리고, 올라간 값을 돌려준다.
          if (outcome.stage !== null && outcome.stage !== undefined) {
            applyStage(characterId, outcome.stage)
          }
        })
        .catch(() => {
          /* 여기서 실패하면 미션을 깼는데도 단계가 그대로다. */
        })
    },
    [applyStage, characterId, result],
  )

  /**
   * 고백은 결국 '특별한 한 마디'다. 별도 API 가 없으므로 대화 흐름을 그대로 태우고,
   * 이번 통화에서 다시 못 하도록 잠근다. 서버가 받은 **뒤에** 결과로 넘어간다 —
   * 보내기도 전에 넘기면 이번 판이 무엇으로 판정됐는지가 서버 기록과 어긋난다.
   */
  const confess = useCallback(() => {
    if (!canConfess) return
    setShowConfessConfirm(false)
    setDidConfess(true)
    void turn.send(CONFESS_LINE).then((ok) => {
      if (ok) finishConversation(true)
      else setDidConfess(false) // 전송 자체가 실패했으면 다시 시도할 수 있게
    })
  }, [canConfess, finishConversation, turn])

  const send = useCallback(() => {
    if (!canSend) return
    const text = input
    setInput('')
    void turn.send(text)
  }, [canSend, input, turn])

  /**
   * 재도전 — 턴과 고백 기록을 비우고 같은 상대와 처음부터 다시 한다.
   *
   * **알려진 quirk(iOS 패리티)**: 여기서 `POST /calls` 를 다시 부르지 않는다. 그래서
   * 재도전 판은 서버에 기록되지 않고, 그 판에서 고백해도 단계가 오르지 않는다.
   * iOS 도 같은 상태라 일부러 맞췄다 — 고치려면 양쪽을 함께 고쳐야 한다.
   */
  const restart = useCallback(() => {
    setResult(null)
    setDidConfess(false)
    setInput('')
    turn.reset()
  }, [turn])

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
    <div className="videocall">
      <CallVideoStage
        posterUrl={posterUrl}
        idleUrls={idleUrls}
        overlayUrl={turn.overlay?.url ?? null}
        overlayPlaying={turn.overlay?.playing ?? false}
        overlayRate={turn.overlay?.rate ?? 1}
        muted={muted}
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
          <button
            type="button"
            className={`videocall__round videocall__round--lg${muted ? '' : ' is-on'}`}
            aria-label={muted ? '소리 켜기' : '소리 끄기'}
            onClick={() => setMuted((value) => !value)}
          >
            <Icon name={muted ? 'volume_off' : 'volume_up'} size={16} filled bold />
          </button>
          <button
            type="button"
            className="videocall__round videocall__round--lg"
            aria-label="행동"
            onClick={() => setShowActions(true)}
          >
            <Icon name="auto_fix_high" size={16} filled bold />
          </button>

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
          characterName={name}
          stage={memberStage ?? 0}
          onRetry={restart}
          onProfile={() => navigate(`/characters/${characterId}`)}
          onClose={() => goBackFromCall()}
        />
      )}

      {turn.errorMessage && (
        <div className="videocall__error" role="alert">
          <span>{turn.errorMessage}</span>
          <button type="button" onClick={turn.clearError}>
            확인
          </button>
        </div>
      )}
    </div>
  )
}

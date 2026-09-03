import { useCallback, useEffect, useRef, useState } from 'react'
import { callApi } from '../api/callApi'
import { conversationApi } from '../api/conversationApi'
import { StreamError } from '../api/conversationStreamApi'
import { runConversationTurn } from '../api/conversationTurnStream'
import {
  CLIP_RATE,
  GATEWAY_BUSY_POLL_MS,
  GATEWAY_BUSY_REMAINING_S,
  SPEECH_GAP_TOLERANCE_MS,
  SPEECH_TICK_MS,
} from '../config/constants'
import type { ConversationTurnEffect } from '../domain/conversationTurnState'
import { DialogueGeneration, DialogueTurnHistory, sentencesIn } from '../domain/dialogueSentenceBuffer'
import { DialogueSubtitleTurn } from '../domain/dialogueSubtitleTurn'
import { callMediaCache } from './media/callMediaCache'
import { ensureAudioContext } from './rtc/audioContext'
import type { RtcVoiceSession } from './rtc/rtcVoiceSession'
import type { SpeechActivity } from './rtc/speechActivity'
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
 * ## 클립 타이밍
 *  - emotion: 고른 즉시 튼다(배속). 말과 겹쳐도 화면은 살아 있다.
 *  - speaking: 원속도로 틀고, **무음 0.8초 + 이 턴의 문장을 다 보낸 뒤**에 끊는다.
 *    문장 사이 틈에 끊겼다가 다시 말하면 되살린다.
 *  - 남은 발화 판단은 200ms 마다 게이트웨이 `GET /api/sessions` busy/queue_len.
 */

export interface CallMessage {
  id: number
  fromMe: boolean
  text: string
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
  /** 무드가 바뀌면 그 무드의 대기 영상을 미리 받아 두게 한다. */
  onMoodChange: (mood: string) => void
  /** 한 턴의 답변이 자막까지 다 흐른 뒤. 턴 소진 판정(finishIfTurnsExhausted)이 여기 물린다. */
  onReplyLanded?: () => void
}

/** 흐르는 꼬리 버블의 가상 id (iOS -2). */
export const PROVISIONAL_SUBTITLE_ID = -2

export function useCallTurn({ characterId, stage, voice, speech, onMoodChange, onReplyLanded }: Options) {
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
  const [errorMessage, setErrorMessage] = useState<string | null>(null)
  const [overlay, setOverlay] = useState<OverlayClip | null>(null)
  const [actionLoading, setActionLoading] = useState(false)
  /** 현재 대화 턴(사용자 발화 + 이어지는 캐릭터 문장)의 메시지 ID. 렌더용 사본. */
  const [turnMessageIds, setTurnMessageIds] = useState<number[]>([])

  const messagesRef = useRef<CallMessage[]>([])
  const nextId = useRef(1)
  /** 지금 턴의 번호. 늦게 도착한 지난 턴의 콜백은 이걸 보고 버린다. */
  const turnSeq = useRef(0)
  const pickedFor = useRef<string | null>(null)
  const lastUserMessage = useRef('')
  const streamedThisTurn = useRef(false)
  const speechDispatchDone = useRef(false)
  const subtitlePresentingRef = useRef(false)
  const activePacer = useRef<StreamTextPacer | null>(null)
  const subtitleTurn = useRef(new DialogueSubtitleTurn())
  const replyHistory = useRef(new DialogueTurnHistory())
  const openingGeneration = useRef(new DialogueGeneration())
  const openingAbort = useRef<AbortController | null>(null)
  const playedPreparedOpening = useRef(false)
  const audio = useRef<HTMLAudioElement | null>(null)
  const abort = useRef<AbortController | null>(null)
  /** speaking 클립을 되살리기 위해 기억해 둔 URL·무드. */
  const armedSpeaking = useRef<{ url: string; mood: string | null } | null>(null)

  const overlayRef = useRef<OverlayClip | null>(null)
  useEffect(() => {
    overlayRef.current = overlay
  }, [overlay])

  const onReplyLandedRef = useRef(onReplyLanded)
  useEffect(() => {
    onReplyLandedRef.current = onReplyLanded
  }, [onReplyLanded])
  const onMoodChangeRef = useRef(onMoodChange)
  useEffect(() => {
    onMoodChangeRef.current = onMoodChange
  }, [onMoodChange])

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
      commitMessages([...messagesRef.current, { id, fromMe, text }])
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
    setTurnMessageIds([])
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
        setOverlay({ url: armed.url, playing: true, rate: 1, kind: 'speaking', mood: armed.mood })
      }

      if (!now && settled && speechDispatchDone.current && current?.kind === 'speaking' && current.playing) {
        setOverlay(null)
        armedSpeaking.current = null
        if (current.mood) onMoodChangeRef.current(current.mood)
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
  }, [speech, voice])

  const handleOverlayEnded = useCallback(() => {
    const current = overlayRef.current
    setOverlay(null)
    if (current?.kind === 'speaking') armedSpeaking.current = null
    if (current?.mood) onMoodChangeRef.current(current.mood)
  }, [])

  /* ---------------------------- 행동 클립 ---------------------------- */

  /**
   * 행동 시트에서 고른 클립. 채팅·TTS 없이 영상만 튼다.
   * 손에 있으면 그 자리에서, 아니면 **배경 줄을 세우고** 이 한 편에 회선을 몰아 준다(iOS triggerAction).
   */
  const playActionClip = useCallback((remoteUrl: string) => {
    const mine = turnSeq.current
    if (callMediaCache.isCached(remoteUrl)) {
      setOverlay({ url: callMediaCache.playbackUrl(remoteUrl), playing: true, rate: CLIP_RATE, kind: 'action', mood: null })
      return
    }
    setActionLoading(true)
    void callMediaCache.fetchNow(remoteUrl).then((local) => {
      setActionLoading(false)
      if (mine !== turnSeq.current && turnSeq.current !== 0) {
        /* 기다리는 사이에 다음 턴이 시작됐어도 행동은 사용자가 직접 누른 것이라 튼다 */
      }
      setOverlay({ url: local, playing: true, rate: CLIP_RATE, kind: 'action', mood: null })
    })
  }, [])

  /* ------------------------------ 음성 ------------------------------ */

  /** 회선이 없을 때의 폴백·미리 합성한 첫 마디. 로컬 파일이라 회선이 없어도 들린다. */
  const speak = useCallback(
    (url: string | null) => {
      audio.current?.pause()
      audio.current = null
      if (!url || url.length === 0) return
      const element = new Audio(url)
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
      if (replyText.length === 0 || pickedFor.current === replyText) return
      pickedFor.current = replyText
      void (async () => {
        const pick = await callApi.pickFollowupClip(characterId, replyText, {
          userMessage: lastUserMessage.current,
          stage,
        })
        if (!pick?.clip || mine !== turnSeq.current) return
        const remote = pick.clip.url
        // 안 받혀 있으면 원격을 스트리밍으로 튼다 — 기다리지 않는다. 다만 fetchNow 가 받는 동안
        // 배경 줄을 세워 회선을 몰아 준다(다음번 같은 클립을 위해).
        void callMediaCache.fetchNow(remote)
        const playable = callMediaCache.playbackUrl(remote)

        if (pick.kind === 'speaking') {
          // 감정이 안 잡힌 평범한 말 — 말하는 영상을 TTS 가 나오는 동안만. 원속도로 틀되 소리가 멎으면 틱이 끊는다.
          armedSpeaking.current = { url: playable, mood: pick.mood }
          setOverlay({ url: playable, playing: true, rate: 1, kind: 'speaking', mood: pick.mood })
          return
        }
        // 감정 클립 — **고른 즉시 튼다.** 말이 끝나기를 기다리면 자막이 뜨고도 몇 초 화면이 굳는다.
        armedSpeaking.current = null
        setOverlay({ url: playable, playing: true, rate: CLIP_RATE, kind: 'emotion', mood: pick.mood })
      })()
    },
    [characterId, stage],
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
          // 발화는 서버가 이 초안을 만들면서 이미 접수하고 있다. 입만 미리 연다.
          if (voice.isConnected) speech.expectSoon()
          return
        }
        case 'clearDraft':
          activePacer.current?.reset()
          activePacer.current = null
          removeMessages(subtitleTurn.current.cancel())
          setProvisionalSubtitle(null)
          setPresenting(false)
          return
        case 'commit': {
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
              onReplyLandedRef.current?.()
            })
            return
          }

          // **흐르던 자막을 여기서 끊지 않는다.** 남은 글자를 다 흘려보낸 뒤에 정본과 맞춘다.
          pacer.finishInput()
          // **자막을 다 흘리기 전에** 고르러 보낸다 — 추론 2초가 말하는 시간 안에 묻힌다.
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
            onReplyLandedRef.current?.()
          })
          return
        }
        default:
          return
      }
    },
    [appendMessage, pickFollowupClip, presentCanonicalSubtitle, removeMessages, revealSubtitle, setPresenting, speech, voice],
  )

  /** 이번 턴의 자막 상태를 비운다(새 턴 시작 시). */
  const resetTurnSubtitle = useCallback(() => {
    streamedThisTurn.current = false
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
      await runConversationTurn(
        {
          kind: 'message',
          characterRef: String(characterId),
          message,
          clientMessageId: crypto.randomUUID(),
          ttsClientId: voice.isConnected ? voice.clientId : null,
          signal,
        },
        applyTurnEffect,
      )
      if (!streamedThisTurn.current) throw new StreamError(200, 'EMPTY_STREAM')
    },
    [applyTurnEffect, characterId, resetTurnSubtitle, voice],
  )

  /* --------------------------- 비스트리밍 턴 -------------------------- */

  /** 기존 방식 — iOS `applyPlayback`. 답변이 다 만들어질 때까지 기다렸다가 한 번에 받는다. */
  const legacyTurn = useCallback(
    async (message: string, signal: AbortSignal) => {
      const response = await conversationApi.send(characterId, message, {
        stage,
        ttsClientId: voice.isConnected ? voice.clientId : null,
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

      if (whole.length > 0) {
        pickFollowupClip(whole, mine)
        setPresenting(true)
        void presentCanonicalSubtitle(whole, mine).then((ok) => {
          if (ok) onReplyLandedRef.current?.()
        })
      }
    },
    [characterId, pickFollowupClip, presentCanonicalSubtitle, setPresenting, speak, speech, stage, voice],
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
      beginSubtitleTurn()
      appendMessage(true, trimmed)
      lastUserMessage.current = trimmed
      setIsSending(true)

      const controller = new AbortController()
      abort.current = controller

      try {
        try {
          await streamTurn(trimmed, controller.signal)
          return true
        } catch (error) {
          if (error instanceof StreamError && error.shouldFallBack) {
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
        setErrorMessage(error instanceof Error ? error.message : '메시지 전송에 실패했습니다.')
        return false
      } finally {
        abort.current = null
        setIsSending(false)
      }
    },
    [appendMessage, beginSubtitleTurn, invalidateOpening, isSending, legacyTurn, stopSpeech, streamTurn],
  )

  /* ------------------------------ 오프닝 ------------------------------ */

  /**
   * 캐릭터가 먼저 말을 건다(turn 0) — iOS `loadGreetingIfNeeded`.
   *
   * 회선이 붙기를 최대 2초 기다린다(못 붙어도 글자는 받는다 — 소리만 없다). 미리 합성한 첫 마디
   * 소리(`preparedAudioUrl`)가 있으면 그걸 먼저 틀고 `ttsClientId` 를 **안 보낸다** — 소리를 낼 쪽은
   * 하나여야 한다. 서버가 이 기능을 꺼 뒀거나 이미 대화가 시작된 run 이면 조용히 넘어간다.
   */
  const startOpening = useCallback(
    async (options: { preparedAudioUrl?: string | null } = {}) => {
      if (messagesRef.current.length > 0 || isSending) return
      const generation = openingGeneration.current.token
      const alive = () =>
        openingGeneration.current.accepts(generation) && messagesRef.current.length === 0 && !isSending

      for (let i = 0; i < 20 && !voice.isConnected; i += 1) {
        if (!alive()) return
        await new Promise<void>((resolve) => setTimeout(resolve, 100))
      }
      if (!alive()) return

      playedPreparedOpening.current = false
      if (options.preparedAudioUrl) {
        speak(callMediaCache.playbackUrl(options.preparedAudioUrl))
        playedPreparedOpening.current = true
      }

      resetTurnSubtitle()
      beginSubtitleTurn()
      const controller = new AbortController()
      openingAbort.current = controller
      setIsOpening(true)
      try {
        await runConversationTurn(
          {
            kind: 'opening',
            characterRef: String(characterId),
            ttsClientId: voice.isConnected && !playedPreparedOpening.current ? voice.clientId : null,
            signal: controller.signal,
          },
          (effect) => {
            if (!openingGeneration.current.accepts(generation)) return
            applyTurnEffect(effect)
          },
        )
      } catch {
        // 첫 마디는 없어도 통화는 된다. 화면에 오류를 띄우지 않는다.
      } finally {
        if (openingAbort.current === controller) openingAbort.current = null
        setIsOpening(false)
      }
    },
    [applyTurnEffect, beginSubtitleTurn, characterId, isSending, resetTurnSubtitle, speak, voice],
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

  /** 재도전 — 턴과 자막·오프닝 상태를 비운다(iOS restartConversation 의 이 훅 몫). */
  const reset = useCallback(() => {
    invalidateOpening()
    abort.current?.abort()
    activePacer.current?.reset()
    activePacer.current = null
    subtitleTurn.current.complete()
    replyHistory.current.beginTurn()
    setProvisionalSubtitle(null)
    setPresenting(false)
    turnSeq.current += 1
    nextId.current = 1
    commitMessages([])
    setOverlay(null)
    armedSpeaking.current = null
    pickedFor.current = null
    lastUserMessage.current = ''
    playedPreparedOpening.current = false
    audio.current?.pause()
    audio.current = null
  }, [commitMessages, invalidateOpening, setPresenting])

  useEffect(
    () => () => {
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
    playActionClip,
    send,
    startOpening,
    invalidateOpening,
    presentFinalDialogue,
    stopSpeech,
    reset,
  }
}

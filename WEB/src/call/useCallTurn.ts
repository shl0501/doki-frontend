import { useCallback, useEffect, useRef, useState } from 'react'
import { callApi } from '../api/callApi'
import { conversationApi } from '../api/conversationApi'
import { streamConversation, StreamError } from '../api/conversationStreamApi'
import { takeSentence } from '../domain/sentences'
import { CLIP_RATE, SPEECH_GAP_TOLERANCE_MS, SPEECH_TICK_MS } from '../config/constants'
import { callMediaCache } from './media/callMediaCache'
import { speakSentence, type RtcVoiceSession } from './rtc/rtcVoiceSession'
import { StreamTextPacer } from './streamTextPacer'
import type { SpeechActivity } from './rtc/speechActivity'

/**
 * 통화 한 턴의 상태머신. iOS `VideoCallView.streamTurn` + `applyPlayback` +
 * `startLipTracking` 이식.
 *
 * ## 턴 시퀀스 (스트리밍 우선)
 * ```
 * 내 메시지 추가
 *   → POST /conversations/{ref}/messages:stream  (연결 시에만 tts_client_id)
 *       draft_delta → 페이서에 넣고(자막은 어절 단위로 한 버블을 키운다),
 *                     완성된 문장은 즉시 직렬 speechChain 으로 /speak
 *       output_ready → 정산: speechDispatchDone, followup-clip 선택,
 *                      자막이 다 흐른 뒤 정본으로 맞춤
 *   → 404/409(스트림 미지원)면 기존 POST 로 폴백. 부분 수신 뒤 오류면 재전송 금지.
 * ```
 *
 * ## 자막은 한 버블
 * 자막은 `messages.last` 하나만 그리므로, 문장마다 새 말풍선을 붙이면 마지막 조각만
 * 보이고 앞 문단은 들리는데 안 보이게 된다. 한 덩어리를 두고 그 안을 키운다.
 *
 * ## 클립 타이밍 (iOS 현행)
 *  - emotion: 고른 즉시 튼다(배속). 말과 겹쳐도 화면은 살아 있다.
 *  - speaking: 원속도로 틀고, **무음 0.8초 + 이 턴의 문장을 다 보낸 뒤**에 끊는다.
 *    문장 사이 100ms 틈에 끊으면 클립이 뜬 지 0.4초 만에 죽는다.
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
  /** 한 턴의 답변이 화면에 붙었다. 턴 소진 판정(finishIfTurnsExhausted)이 여기 물린다. */
  onReplyLanded?: () => void
}

export function useCallTurn({
  characterId,
  stage,
  voice,
  speech,
  onMoodChange,
  onReplyLanded,
}: Options) {
  const [messages, setMessages] = useState<CallMessage[]>([])
  const [isSending, setIsSending] = useState(false)
  const [errorMessage, setErrorMessage] = useState<string | null>(null)
  const [overlay, setOverlay] = useState<OverlayClip | null>(null)

  const nextId = useRef(1)
  /**
   * 지금 턴의 번호. 클립 선택·다운로드에 1~2초 걸리는데 그 사이 사용자가 다음 메시지를
   * 보내면 지난 턴의 클립이 뒤늦게 화면에 얹힌다. 세대가 다르면 그냥 버린다.
   */
  const turnSeq = useRef(0)
  /** 이번 턴에 이미 행동을 고른 발화. 같은 발화로 선택이 두 번 나가면 클립이 연달아 뜬다. */
  const pickedFor = useRef<string | null>(null)
  /** 이번 턴에 사용자가 한 말. 클립을 고를 때 캐릭터 대사와 함께 넘긴다. */
  const lastUserMessage = useRef('')
  /** 이번 턴을 스트리밍으로 받아 화면·음성에 이미 썼는가. 폴백 여부를 이걸로 가른다. */
  const streamedThisTurn = useRef(false)
  /** 음성 발송을 한 줄로 세운다. 겹쳐 보내면 순서가 뒤섞인다. */
  const speechChain = useRef<Promise<void>>(Promise.resolve())
  /** 이 턴의 문장을 전부 보냈는가. 말하는 영상을 끊는 기준이다. */
  const speechDispatchDone = useRef(false)
  /** 지금 자막을 흘리고 있는 페이서. 새 턴이 시작되면 재운다. */
  const activePacer = useRef<StreamTextPacer | null>(null)
  const audio = useRef<HTMLAudioElement | null>(null)
  const abort = useRef<AbortController | null>(null)

  /** 최신 overlay 를 틱 루프에서 읽기 위한 거울. 갱신은 커밋 뒤에 한다. */
  const overlayRef = useRef<OverlayClip | null>(null)
  useEffect(() => {
    overlayRef.current = overlay
  }, [overlay])

  const onReplyLandedRef = useRef(onReplyLanded)
  useEffect(() => {
    onReplyLandedRef.current = onReplyLanded
  }, [onReplyLanded])

  const usedTurns = messages.filter((message) => message.fromMe).length

  const append = useCallback((fromMe: boolean, text: string) => {
    setMessages((prev) => [...prev, { id: nextId.current++, fromMe, text }])
  }, [])

  /** 자막 버블 하나를 키운다. 마지막이 상대 말이 아니면 새로 붙인다. */
  const replaceLastReply = useCallback((text: string) => {
    setMessages((prev) => {
      const last = prev[prev.length - 1]
      if (!last || last.fromMe) {
        return [...prev, { id: nextId.current++, fromMe: false, text }]
      }
      return [...prev.slice(0, -1), { ...last, text }]
    })
  }, [])

  const dropLastReply = useCallback(() => {
    setMessages((prev) => {
      const last = prev[prev.length - 1]
      if (!last || last.fromMe) return prev
      return prev.slice(0, -1)
    })
  }, [])

  /* ----------------------- speaking 클립 컷 틱 ----------------------- */

  /**
   * iOS `startLipTracking` 의 컷 부분. **침묵이 0.8초 이어지고, 이 턴의 문장을 다 보낸
   * 뒤에만** 말하기 영상을 끊는다. 전이 순간에만 보면 "OFF 로 바뀐 뒤 계속 조용한"
   * 상태를 못 잡으므로 매 틱 다시 확인한다.
   */
  useEffect(() => {
    let silentSince: number | null = null
    const id = window.setInterval(() => {
      const now = speech.isSpeaking
      if (now) {
        silentSince = null
        return
      }
      if (silentSince === null) silentSince = performance.now()
      const settled = performance.now() - silentSince >= SPEECH_GAP_TOLERANCE_MS
      if (!settled || !speechDispatchDone.current) return

      const current = overlayRef.current
      if (current?.kind === 'speaking' && current.playing) {
        setOverlay(null)
        if (current.mood) onMoodChange(current.mood)
      }
    }, SPEECH_TICK_MS)
    return () => window.clearInterval(id)
  }, [speech, onMoodChange])

  /* -------------------------- 오버레이 종료 -------------------------- */

  const handleOverlayEnded = useCallback(() => {
    const current = overlayRef.current
    setOverlay(null)
    // 좋은 클립 뒤엔 좋은 idle, 나쁜 클립 뒤엔 나쁜 idle 로 잇는다.
    if (current?.mood) onMoodChange(current.mood)
  }, [onMoodChange])

  /* ---------------------------- 행동 클립 ---------------------------- */

  /** 행동 시트에서 고른 클립. 채팅·TTS 없이 영상만 튼다. */
  const playActionClip = useCallback((remoteUrl: string) => {
    callMediaCache.prefetch([remoteUrl])
    setOverlay({
      url: callMediaCache.playbackUrl(remoteUrl),
      playing: true,
      rate: CLIP_RATE,
      kind: 'action',
      mood: null,
    })
  }, [])

  /* ------------------------------ 음성 ------------------------------ */

  /** 회선이 없을 때의 폴백. 서버가 만들어 둔 mp3 를 그냥 튼다. */
  const playFallbackAudio = useCallback(
    (url: string | null) => {
      audio.current?.pause()
      audio.current = null
      if (!url || url.length === 0) return
      const element = new Audio(url)
      audio.current = element
      // 자동재생 정책: 통화는 사용자 제스처(통화 시작) 뒤라 보통 통과한다.
      void element.play().catch(() => {})
      // mp3 경로에서는 잴 소리가 그래프에 없다. 자막이 뜨는 동안 입을 열어 둔다.
      speech.expectSoon()
    },
    [speech],
  )

  /**
   * 문장 하나를 발송 줄 끝에 세운다.
   *
   * **문장마다 Promise 를 따로 띄우면 안 된다.** 동시에 떠서 순서가 뒤섞이고 소리가
   * 겹친다 — voice-service 는 "한 이벤트 = 한 발화"를 전제로 순서대로 받는다.
   */
  const enqueueSpeech = useCallback(
    (sentence: string) => {
      const line = sentence
      speechChain.current = speechChain.current.then(async () => {
        // 소리가 도착하기 전에 입을 연다 — 조각이 화면에 뜨기까지 버퍼만큼 걸린다.
        speech.expectSoon()
        // 거부를 삼킨다 — 여기서 던지면 줄 전체가 끊겨 speaking 클립이 영영 안 잘린다.
        await speakSentence(voice.clientId, line).catch(() => {})
      })
    },
    [speech, voice],
  )

  /* ---------------------------- 클립 선택 ---------------------------- */

  const pickFollowupClip = useCallback(
    async (replyText: string, mine: number) => {
      const pick = await callApi.pickFollowupClip(characterId, replyText, {
        userMessage: lastUserMessage.current,
        stage,
      })
      // 고르는 사이에 다음 턴이 시작됐으면 이 결과는 버린다.
      if (!pick?.clip || mine !== turnSeq.current) return

      const remote = pick.clip.url
      callMediaCache.prefetch([remote])
      const playable = callMediaCache.playbackUrl(remote)

      if (pick.kind === 'speaking') {
        // 감정이 안 잡힌 평범한 말 — 말하는 영상을 TTS 가 나오는 동안만.
        // 원속도로 틀되, 소리가 멎으면 위 티커가 곧바로 끊는다.
        setOverlay({ url: playable, playing: true, rate: 1, kind: 'speaking', mood: pick.mood })
        return
      }

      // 감정 클립 — **고른 즉시 튼다.** 말이 끝나기를 기다렸더니 자막이 뜨고도 몇 초
      // 동안 화면이 그대로라 굳은 것처럼 보였다(iOS onFirstFrame 즉시 재생과 동일).
      setOverlay({
        url: playable,
        playing: true,
        rate: CLIP_RATE,
        kind: 'emotion',
        mood: pick.mood,
      })
    },
    [characterId, stage],
  )

  /* --------------------------- 스트리밍 턴 --------------------------- */

  /**
   * 한 턴을 스트리밍으로 받는다 — iOS `streamTurn` 포팅.
   * 자막만 페이서를 거치고, 음성은 문장이 완성되는 즉시 내보낸다.
   */
  const streamTurn = useCallback(
    async (message: string) => {
      streamedThisTurn.current = false
      speechDispatchDone.current = false
      let pending = ''
      let spoken = ''
      let revealed = ''

      // 지난 턴 페이서를 먼저 재운다. 자막은 서버보다 훨씬 느리게 흐른다(9초 대 2.8초).
      // 죽지 않은 옛 페이서가 새 말풍선을 지난 턴 대사로 덮어쓰면 안 된다.
      activePacer.current?.reset()

      const mine = turnSeq.current + 1 // 이 턴의 번호. 아래 콜백이 자기 턴인지 확인한다.
      const pacer = new StreamTextPacer((word) => {
        // 늦게 도착한 지난 턴의 조각은 버린다.
        if (mine !== turnSeq.current) return
        revealed += word
        replaceLastReply(revealed.trim())
      })
      activePacer.current = pacer

      for await (const event of streamConversation(String(characterId), message, {
        ttsClientId: voice.isConnected ? voice.clientId : null,
      })) {
        switch (event.type) {
          case 'draft_delta': {
            if (!streamedThisTurn.current) {
              // 첫 조각이다. 지금부터가 이 턴의 답이다.
              streamedThisTurn.current = true
              turnSeq.current += 1
            }
            // 자막만 페이서를 거친다.
            pacer.append(event.text)
            // **음성은 도착 즉시 보낸다.** 자막 속도에 묶으면 소리까지 느려진다.
            pending += event.text
            for (;;) {
              const [sentence, rest] = takeSentence(pending)
              pending = rest
              if (sentence === null) break
              // 회선이 없으면 이 턴은 무음이다 — 서버가 mp3 를 만들지 않는다.
              if (!voice.isConnected || spoken.includes(sentence)) continue
              spoken += sentence
              enqueueSpeech(sentence)
            }
            break
          }

          case 'draft_reset': {
            // 초안이 무효가 됐다. 이 턴에 그린 말풍선을 걷는다.
            pacer.reset()
            revealed = ''
            if (streamedThisTurn.current) dropLastReply()
            streamedThisTurn.current = false
            pending = ''
            break
          }

          case 'sentence':
            // 표시는 초안이 이미 했다. 서버 확정본은 output_ready 에서 맞춘다.
            break

          case 'output_ready': {
            // **비우지 않는다.** 서버는 2.8초에 끝나지만 자막 표시는 그보다 길다.
            // 붙잡아 두던 마지막 어절 규칙만 푼다.
            pacer.finishInput()
            const whole = event.segments
              .map((segment) => segment.trim())
              .filter((segment) => segment.length > 0)
              .join(' ')

            if (whole.length > 0 && !streamedThisTurn.current) {
              // 재접속 등으로 초안 없이 확정본만 왔다. 한 덩어리로 붙인다.
              turnSeq.current += 1
              append(false, whole)
              streamedThisTurn.current = true
              if (voice.isConnected) {
                for (const segment of event.segments) enqueueSpeech(segment)
              }
            }
            pending = ''

            // 더 보낼 문장이 없다. 마지막 발송까지 끝나야 "다 보냈다"이다 —
            // 그 전에 표시하면 위 티커가 남은 소리를 두고 영상을 끊는다.
            void speechChain.current.then(() => {
              speechDispatchDone.current = true
            })

            // **영상과 정산은 자막을 기다리지 않는다.**
            onReplyLandedRef.current?.()
            if (whole.length > 0 && pickedFor.current !== whole) {
              pickedFor.current = whole
              void pickFollowupClip(whole, turnSeq.current)
            }

            // 정본 맞추기는 자막이 다 흐른 뒤 뒤에서 한다. 초안으로 그린 글과
            // 서버 확정본이 다를 때(안전 가드가 고친 경우)만 티가 난다.
            if (whole.length > 0 && streamedThisTurn.current) {
              const settled = turnSeq.current
              void pacer.drain().then(() => {
                if (settled !== turnSeq.current) return // 다음 턴이 시작됐다
                replaceLastReply(whole)
              })
            }
            break
          }

          case 'failed': {
            pacer.reset()
            revealed = ''
            if (streamedThisTurn.current) dropLastReply()
            streamedThisTurn.current = false
            throw new StreamError(200, event.code)
          }
        }
      }

      if (!streamedThisTurn.current) {
        // 한 마디도 못 받았다. 폴백이 이어받게 둔다.
        throw new StreamError(200, 'EMPTY_STREAM')
      }
    },
    [append, characterId, dropLastReply, enqueueSpeech, pickFollowupClip, replaceLastReply, voice],
  )

  /* --------------------------- 비스트리밍 턴 -------------------------- */

  /** 기존 방식 — iOS `applyPlayback`. 답변이 다 만들어질 때까지 기다렸다가 한 번에 받는다. */
  const legacyTurn = useCallback(
    async (message: string, signal: AbortSignal) => {
      const response = await conversationApi.send(characterId, message, {
        stage,
        // 회선이 열려 있을 때만 넘긴다. 안 그러면 서버가 mp3 를 안 만들어 소리가 아예 없다.
        ttsClientId: voice.isConnected ? voice.clientId : null,
        signal,
      })

      // 새 턴이다. 지난 턴이 남긴 것은 재생 중이든 대기 중이든 다 버린다.
      turnSeq.current += 1
      const mine = turnSeq.current
      setOverlay(null)

      const replies = (response.replies ?? [])
        .map((item) => item.reply.trim())
        .filter((text) => text.length > 0)

      // 한 턴의 답변은 **한 덩어리로** 넣는다. 자막은 `messages.last` 하나만 그리므로
      // 조각마다 넣으면 앞 문단은 들리는데 화면에는 없는 상태가 된다.
      const whole = replies.join(' ')
      if (whole.length > 0) {
        append(false, whole)
        onReplyLandedRef.current?.()
      }

      // 음성. 회선이 열려 있으면 스트리밍, 아니면 mp3. 둘을 같이 틀면 겹쳐 들린다.
      if (voice.isConnected) {
        for (const reply of replies) enqueueSpeech(reply)
        void speechChain.current.then(() => {
          speechDispatchDone.current = true
        })
      } else {
        playFallbackAudio(response.audio_url)
      }

      // 말하기 뒤에 붙일 클립을 지금 고르러 보낸다.
      if (whole.length > 0 && pickedFor.current !== whole) {
        pickedFor.current = whole
        void pickFollowupClip(whole, mine)
      }
    },
    [append, characterId, enqueueSpeech, pickFollowupClip, playFallbackAudio, stage, voice],
  )

  /* ------------------------------ 전송 ------------------------------ */

  const send = useCallback(
    async (text: string): Promise<boolean> => {
      const trimmed = text.trim()
      if (trimmed.length === 0 || isSending) return false

      append(true, trimmed)
      lastUserMessage.current = trimmed
      setIsSending(true)

      const controller = new AbortController()
      abort.current = controller

      try {
        // 스트리밍을 먼저 시도한다. 위임 대상이 아니거나 서버가 스트림을 꺼 뒀으면
        // 예전 경로로 내려간다.
        try {
          await streamTurn(trimmed)
          return true
        } catch (error) {
          if (error instanceof StreamError && error.shouldFallBack) {
            // 폴백 진행
          } else if (streamedThisTurn.current) {
            // 대사를 이미 받아 화면과 음성에 썼다. 다시 보내면 같은 말을 두 번 한다.
            throw error
          }
        }
        await legacyTurn(trimmed, controller.signal)
        return true
      } catch (error) {
        setErrorMessage(error instanceof Error ? error.message : '메시지 전송에 실패했습니다.')
        return false
      } finally {
        abort.current = null
        setIsSending(false)
      }
    },
    [append, isSending, legacyTurn, streamTurn],
  )

  /* ---------------------------- 정리/리셋 ---------------------------- */

  /** 정산이 준 마지막 대사(final_dialogue)를 자막에 덧붙인다. */
  const appendReply = useCallback(
    (text: string) => {
      append(false, text)
    },
    [append],
  )

  const reset = useCallback(() => {
    setMessages([])
    setOverlay(null)
    nextId.current = 1
    pickedFor.current = null
    lastUserMessage.current = ''
    activePacer.current?.reset()
    audio.current?.pause()
    audio.current = null
  }, [])

  useEffect(
    () => () => {
      abort.current?.abort()
      activePacer.current?.reset()
      audio.current?.pause()
      audio.current = null
    },
    [],
  )

  return {
    messages,
    usedTurns,
    isSending,
    errorMessage,
    clearError: () => setErrorMessage(null),
    overlay,
    handleOverlayEnded,
    playActionClip,
    send,
    appendReply,
    reset,
  }
}

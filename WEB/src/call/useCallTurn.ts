import { useCallback, useEffect, useRef, useState } from 'react'
import { callApi } from '../api/callApi'
import { conversationApi } from '../api/conversationApi'
import { CLIP_RATE } from '../config/constants'
import { callMediaCache } from './media/callMediaCache'
import { speakSentence, type RtcVoiceSession } from './rtc/rtcVoiceSession'
import type { SpeechActivity } from './rtc/speechActivity'

/**
 * 통화 한 턴의 상태머신. iOS `VideoCallView.applyPlayback` + `startLipTracking` 이식.
 *
 * ## 턴 시퀀스
 * ```
 * 내 메시지 추가
 *   → POST /conversations/{id}/messages  (stage, 연결 시에만 tts_client_id, 60s)
 *   → turnSeq++ · 이전 오버레이 폐기
 *   → replies[] 를 자막으로 하나씩 추가
 *   → 음성:  연결됨 ? expectSoon + 문장별 POST /bridge/speak(순차)
 *                  : 응답 audio_url 을 <audio> 로 재생
 *   → POST /characters/{id}/followup-clip (8s, 실패 무시)
 *        kind "speaking" → 즉시 1.0배속으로 틀고, 소리가 멎으면 컷
 *        kind "emotion"  → 물려만 두고, 소리 ON→OFF 엣지에 1.35배속으로 튼다
 * ```
 *
 * ## 왜 클립을 따로 부르나
 * 이 클립은 캐릭터가 말을 마친 **뒤에야** 화면에 쓰이므로 답변을 붙잡을 이유가 없다.
 * 답변을 받자마자 부르면 음성이 흐르는 6~10초 안에 고르기와 내려받기가 모두 끝난다.
 *
 * ## 레거시 재생 계획은 쓰지 않는다
 * 응답의 `playback`(reaction → speaking → followup, reverse_url 부메랑)은 iOS 에서
 * 이미 죽은 코드다(`VideoCallView.swift:1093` 의 이른 `return`). 여기서도 안 읽는다.
 */

export interface CallMessage {
  id: number
  fromMe: boolean
  text: string
}

export interface OverlayClip {
  /** 재생용 URL(로컬 캐시 또는 원격). */
  url: string
  /** 지금 트는 중인가. false 면 물려만 둔 상태(감정 클립 대기). */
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
}

export function useCallTurn({ characterId, stage, voice, speech, onMoodChange }: Options) {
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
  /**
   * 이번 턴에 이미 행동을 고른 발화. 한 대화에 하나만 고른다 —
   * 같은 발화로 선택이 두 번 나가면 클립이 연달아 두 개 뜬다.
   */
  const pickedFor = useRef<string | null>(null)
  const audio = useRef<HTMLAudioElement | null>(null)
  const abort = useRef<AbortController | null>(null)
  /**
   * 최신 overlay 를 이벤트 콜백에서 읽기 위한 거울.
   *
   * 이게 없으면 speechActivity 구독을 overlay 가 바뀔 때마다 다시 걸어야 하고,
   * 그 사이에 오는 전환을 놓친다. 갱신은 커밋 뒤에 한다 — 렌더 중 ref 쓰기는
   * 동시성 렌더에서 버려진 렌더의 값을 남길 수 있다.
   */
  const overlayRef = useRef<OverlayClip | null>(null)
  useEffect(() => {
    overlayRef.current = overlay
  }, [overlay])

  const usedTurns = messages.filter((message) => message.fromMe).length

  const append = useCallback((fromMe: boolean, text: string) => {
    setMessages((prev) => [...prev, { id: nextId.current++, fromMe, text }])
  }, [])

  /* ------------------------ 소리 ON→OFF 엣지 ------------------------ */

  useEffect(() => {
    const dispose = speech.onTransition((speaking) => {
      if (speaking) return
      const current = overlayRef.current
      if (!current) return

      // TTS 가 멎었다. 말하기 영상이 돌고 있으면 여기서 끊는다 —
      // 소리 없이 입만 움직이는 15초를 끝까지 틀 이유가 없다.
      if (current.kind === 'speaking' && current.playing) {
        setOverlay(null)
        if (current.mood) onMoodChange(current.mood)
        return
      }

      // 준비된 감정 클립이 있으면 바로 튼다.
      if (current.kind === 'emotion' && !current.playing) {
        setOverlay({ ...current, playing: true })
      }
    })
    return dispose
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

  const pickFollowupClip = useCallback(
    async (replyText: string, mine: number) => {
      const pick = await callApi.pickFollowupClip(characterId, replyText, stage)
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

      // 감정 클립 — 말이 끝나는 순간 준비돼 있으면 바로 튼다. 배속.
      setOverlay({
        url: playable,
        playing: false,
        rate: CLIP_RATE,
        kind: 'emotion',
        mood: pick.mood,
      })
    },
    [characterId, stage],
  )

  /* ------------------------------ 전송 ------------------------------ */

  const send = useCallback(
    async (text: string): Promise<boolean> => {
      const trimmed = text.trim()
      if (trimmed.length === 0 || isSending) return false

      append(true, trimmed)
      setIsSending(true)

      const controller = new AbortController()
      abort.current = controller

      try {
        const response = await conversationApi.send(characterId, trimmed, {
          stage,
          // 회선이 열려 있을 때만 넘긴다. 안 그러면 서버가 mp3 를 안 만들어 소리가 아예 없다.
          ttsClientId: voice.isConnected ? voice.clientId : null,
          signal: controller.signal,
        })

        // 새 턴이다. 지난 턴이 남긴 것은 재생 중이든 대기 중이든 다 버린다 —
        // 사용자가 말을 끊고 다음 얘기를 시작했으니 화면도 따라가야 한다.
        turnSeq.current += 1
        const mine = turnSeq.current
        setOverlay(null)

        const replies = (response.replies ?? []).map((item) => item.reply).filter((t) => t.length > 0)
        for (const reply of replies) append(false, reply)

        // 음성. 회선이 열려 있으면 스트리밍, 아니면 mp3. 둘을 같이 틀면 겹쳐 들린다.
        if (voice.isConnected) {
          // 소리가 도착하기 전에 입을 연다 — 조각이 화면에 뜨기까지 버퍼만큼 걸린다.
          speech.expectSoon()
          void (async () => {
            for (const reply of replies) {
              await speakSentence(voice.clientId, reply)
            }
          })()
        } else {
          playFallbackAudio(response.audio_url)
        }

        // 말하기 뒤에 붙일 클립을 지금 고르러 보낸다.
        const joined = replies.join(' ')
        if (joined.length > 0 && pickedFor.current !== joined) {
          pickedFor.current = joined
          void pickFollowupClip(joined, mine)
        }

        return true
      } catch (error) {
        setErrorMessage(error instanceof Error ? error.message : '메시지 전송에 실패했습니다.')
        return false
      } finally {
        abort.current = null
        setIsSending(false)
      }
    },
    [append, characterId, isSending, stage, voice, speech, playFallbackAudio, pickFollowupClip],
  )

  /* ---------------------------- 정리/리셋 ---------------------------- */

  const reset = useCallback(() => {
    setMessages([])
    setOverlay(null)
    nextId.current = 1
    pickedFor.current = null
    audio.current?.pause()
    audio.current = null
  }, [])

  useEffect(
    () => () => {
      abort.current?.abort()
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
    reset,
  }
}

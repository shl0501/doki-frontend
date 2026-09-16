import { useCallback, useEffect, useRef, useState } from 'react'
import { fetchTurnVoice, VOICE_TURN_NOT_FOUND, VOICE_TURN_NOT_READY } from '../api/callVoiceApi'
import { ApiError, isAbortError } from '../api/client'
import type { ReplaySource } from '../domain/callTurnVoice'
import { callMediaCache } from './media/callMediaCache'
import type { SpeechActivity } from './rtc/speechActivity'

/**
 * 지나간 대사 다시 듣기.
 *
 * ### 회선을 건드리지 않는다
 * 이 소리는 통화 회선 **밖**에서 `<audio>` 로 난다. `voice.setMuted`/`voice.flush` 는 살아 있는
 * 회선의 끼어들기 장치라 여기서 부르면 안 된다 — 다시 듣다가 캐릭터의 다음 말을 죽인다.
 * 대신 지금 소리가 나는 중이면 애초에 버튼을 잠근다(`domain/callTurnVoice.canReplay`).
 *
 * ### 두 갈래
 *  - `stream` — 인증이 필요한 조각(wav)을 바이트로 받아 objectURL 로 **순서대로** 잇는다.
 *    `<audio src>` 에 Bearer 를 못 실어서 이렇게 돈다.
 *  - `file` — 이미 아는 mp3 주소. 통화 캐시에 있으면 그걸 쓴다(그 URL 은 캐시 것이라 revoke 금지).
 *
 * ### 세대 토큰
 * 다음 다시 듣기·중지·언마운트가 진행 중이던 것을 즉시 무효로 만든다. 늦게 도착한 조각이
 * 새 재생 위에 겹쳐 터지지 않게.
 */

const NOT_READY_MESSAGE = '아직 준비 중이에요. 잠시 뒤 다시 눌러 주세요.'
const NOT_FOUND_MESSAGE = '이 대사의 소리는 남아 있지 않아요.'
const FAILED_MESSAGE = '다시 듣기에 실패했어요.'

export interface ReplayActive {
  turnKey: number
  status: 'loading' | 'playing'
}

function messageFor(error: unknown): string {
  if (error instanceof ApiError) {
    if (error.code === VOICE_TURN_NOT_READY) return NOT_READY_MESSAGE
    if (error.code === VOICE_TURN_NOT_FOUND) return NOT_FOUND_MESSAGE
  }
  return FAILED_MESSAGE
}

export function useVoiceReplay({ characterId, speech }: { characterId: number; speech: SpeechActivity }) {
  const [active, setActive] = useState<ReplayActive | null>(null)
  // 처음 값은 여기서 읽는다 — 이펙트에서 setState 로 맞추면 렌더가 한 번 더 돈다.
  const [speaking, setSpeaking] = useState(() => speech.isSpeaking)
  const [error, setError] = useState<string | null>(null)

  const generation = useRef(0)
  const abort = useRef<AbortController | null>(null)
  const audio = useRef<HTMLAudioElement | null>(null)
  /** 이 훅이 만든 objectURL 만 담는다 — 캐시가 준 URL 은 캐시가 거둔다. */
  const objectUrls = useRef<string[]>([])

  // 살아 있는 회선의 "말하는 중"을 그대로 React 상태로 옮긴다. 버튼 잠금이 이걸 본다.
  useEffect(() => speech.onTransition(setSpeaking), [speech])

  const release = useCallback(() => {
    if (audio.current) {
      audio.current.onended = null
      audio.current.pause()
      audio.current = null
    }
    for (const url of objectUrls.current) URL.revokeObjectURL(url)
    objectUrls.current = []
  }, [])

  const stop = useCallback(() => {
    generation.current += 1
    abort.current?.abort()
    abort.current = null
    release()
    setActive(null)
    setError(null)
  }, [release])

  const play = useCallback(
    (turnKey: number, source: ReplaySource) => {
      generation.current += 1
      const mine = generation.current
      abort.current?.abort()
      abort.current = null
      release()
      setError(null)

      const alive = () => mine === generation.current
      const finish = () => {
        if (!alive()) return
        release()
        setActive(null)
      }
      const fail = () => {
        if (!alive()) return
        release()
        setActive(null)
        setError(FAILED_MESSAGE)
      }

      /** 조각을 하나씩 잇는다 — 한 번에 다 걸면 겹쳐서 난다. */
      const step = (urls: string[], index: number) => {
        if (!alive()) return
        if (index >= urls.length) {
          finish()
          return
        }
        const element = new Audio(urls[index])
        audio.current = element
        element.onended = () => step(urls, index + 1)
        void element.play().catch(fail)
      }

      if (source.kind === 'file') {
        setActive({ turnKey, status: 'playing' })
        const element = new Audio(callMediaCache.playbackUrl(source.url))
        audio.current = element
        element.onended = finish
        void element.play().catch(fail)
        return
      }

      setActive({ turnKey, status: 'loading' })
      const controller = new AbortController()
      abort.current = controller
      void (async () => {
        let blobs: Blob[]
        try {
          blobs = await fetchTurnVoice(characterId, source.turnId, controller.signal)
        } catch (caught) {
          if (!alive() || isAbortError(caught)) return
          setActive(null)
          setError(messageFor(caught))
          return
        }
        if (!alive()) return
        if (blobs.length === 0) {
          setActive(null)
          setError(NOT_FOUND_MESSAGE)
          return
        }
        objectUrls.current = blobs.map((blob) => URL.createObjectURL(blob))
        setActive({ turnKey, status: 'playing' })
        step(objectUrls.current, 0)
      })()
    },
    [characterId, release],
  )

  useEffect(
    () => () => {
      generation.current += 1
      abort.current?.abort()
      abort.current = null
      release()
    },
    [release],
  )

  return { active, speaking, error, play, stop }
}

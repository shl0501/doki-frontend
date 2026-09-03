import { useEffect, useRef, useState } from 'react'
import { useNavigate, useParams, useSearchParams } from 'react-router-dom'
import { Avatar } from '../../components/Avatar'
import { Icon } from '../../components/Icon'
import { callApi } from '../../api/callApi'
import { characterApi } from '../../api/characterApi'
import type { CallClips } from '../../api/types'
import { callMediaCache } from '../../call/media/callMediaCache'
import { RtcVoiceSession } from '../../call/rtc/rtcVoiceSession'
import { voiceSessionHandoff } from '../../call/voiceSessionHandoff'
import {
  CONNECT_DOTS_INTERVAL_MS,
  CONNECT_GIRLFRIEND_MAX_WAIT_MS,
  CONNECT_MAX_WAIT_MS,
  CONNECT_MIN_WAIT_MS,
  GIRLFRIEND_STAGE,
} from '../../config/constants'
import { buildCallStageCatalog } from '../../domain/callStageCatalog'
import { useStageStore } from '../../stores/stageStore'
import './CallConnectingPage.css'

/**
 * 통화 연결 화면. iOS `CallConnectingView` 대응.
 *
 * 실제 전화가 잠깐 울리는 그 구간을 흉내 내면서, **회선과 영상을 같이** 준비한다.
 *
 * 회선(`RtcVoiceSession`)은 여기서 열어 통화 화면에 넘긴다(`voiceSessionHandoff`) — 첫 마디 요청에
 * `ttsClientId` 가 실리려면 그때 회선이 이미 서 있어야 한다. 첫 마디 자체는 여기서 받지 않는다
 * (서버가 대사를 만드는 순간 음성도 쏘는 구조라 연결 화면인데 소리가 먼저 난다).
 *
 * 영상은 **바로 쓰일 것을 순서대로 한 편씩** 받는다: 첫 대사 음성(60~90KB, 맨 앞) → 인사 →
 * 대기(good) → 말하기 → 행동 → (여자친구) 다른 단계 대기 한 편씩. 한꺼번에 걸면 회선을 나눠 써서
 * 마감까지 하나도 못 끝낸다. 마감(15초 / 여자친구 40초)을 넘기면 못 받은 것은 스트리밍으로 틀고
 * 남은 것은 뒤에서 계속 받는다. 최소 2.5초는 머문다 — 즉시 넘어가면 연결됐다는 감각이 없다.
 *
 * 통화 화면으로는 `replace` 로 넘어간다 — history 가 [원래 화면, 픽커, 통화] 가 되어
 * 통화 종료 시 `navigate(-1)` 이 픽커로 돌아간다(여자친구 직행은 [원래 화면, 통화]라 온 자리로).
 */
export default function CallConnectingPage() {
  const { characterId = '' } = useParams()
  const [searchParams] = useSearchParams()
  const navigate = useNavigate()
  const numericId = Number.parseInt(characterId, 10)
  const stageIndex = Number.parseInt(searchParams.get('stage') ?? '1', 10) || 1
  const directSuffix = searchParams.get('direct') === '1' ? '&direct=1' : ''

  const isGirlfriend = useStageStore((state) => state.stages[characterId] === GIRLFRIEND_STAGE)

  const [name, setName] = useState('')
  const [photoUrl, setPhotoUrl] = useState<string | null>(null)
  const [stageName, setStageName] = useState<string | null>(null)
  const [dots, setDots] = useState(0)
  const cancelled = useRef(false)

  /* -------------------------- 점 애니메이션 -------------------------- */

  useEffect(() => {
    const timer = window.setInterval(() => setDots((value) => (value + 1) % 4), CONNECT_DOTS_INTERVAL_MS)
    return () => window.clearInterval(timer)
  }, [])

  /* ---------------------------- 준비 ---------------------------- */

  useEffect(() => {
    cancelled.current = false
    const started = performance.now()
    const controller = new AbortController()
    const sleep = (ms: number) => new Promise<void>((resolve) => window.setTimeout(resolve, ms))

    // 통화마다 새 회선이다. 지난 통화의 client_id 를 물려 쓰면 서버가 옛 세션으로 소리를 쏜다.
    const voice = new RtcVoiceSession()
    const handoffKey = voiceSessionHandoff.makeKey(characterId, stageIndex)
    let claimed = false

    const goToCall = () => {
      voiceSessionHandoff.offer(handoffKey, voice)
      claimed = true
      navigate(`/call/${characterId}/video?stage=${stageIndex}&voice=${encodeURIComponent(handoffKey)}${directSuffix}`, {
        replace: true,
      })
    }

    const holdRemaining = async () => {
      const remaining = CONNECT_MIN_WAIT_MS - (performance.now() - started)
      if (remaining > 0) await sleep(remaining)
    }

    const otherStageIdles = async (catalogStages: number[]): Promise<string[]> => {
      const others = catalogStages.filter((index) => index !== stageIndex)
      if (others.length === 0) return []
      const sets = await Promise.all(
        others.map((index) =>
          callApi
            .clips(numericId, index, controller.signal)
            .then((set): string | null => {
              // 서버가 그 단계 세트가 없으면 아래 단계로 내려 준다(ADR-0015). 그때는 담지 않는다.
              if (set.stage !== index) return null
              return set.idle?.good?.[0]?.url ?? null
            })
            .catch(() => null),
        ),
      )
      return sets.filter((url): url is string => Boolean(url))
    }

    const prepareMedia = async () => {
      if (!Number.isFinite(numericId)) {
        await holdRemaining()
        return
      }

      // 사진 먼저 — 배경이 비어 있는 시간을 없앤다. 같은 응답에서 첫 대사 음성 주소와 다른 단계 목록도 챙긴다.
      let openingAudioUrl: string | null = null
      let unlockedOthers: number[] = []
      try {
        const detail = await characterApi.profile(numericId, controller.signal)
        if (cancelled.current) return
        setName(detail.name ?? '')
        setPhotoUrl(detail.profile_photo_url)
        const option = (detail.stages ?? []).find((item) => item.index === stageIndex)
        setStageName(option?.label ?? null)
        // 여자친구에게는 정해진 첫 마디가 없다 — 서버도 안 내려준다.
        if (!isGirlfriend) openingAudioUrl = option?.opening_audio ?? null
        if (isGirlfriend) {
          try {
            unlockedOthers = buildCallStageCatalog(detail)
              .stages.filter((stage) => stage.isUnlocked)
              .map((stage) => stage.index)
          } catch {
            unlockedOthers = []
          }
        }
      } catch {
        /* 사진 없이 진행 */
      }

      let clips: CallClips | null = null
      try {
        clips = await callApi.clips(numericId, stageIndex, controller.signal)
      } catch {
        /* 클립을 못 받아도 통화는 시작한다 — 화면이 포스터로 시작할 뿐이다 */
      }
      let actionUrls: string[] = []
      try {
        actionUrls = (await callApi.actions(numericId, stageIndex, controller.signal)).map((action) => action.url)
      } catch {
        /* 행동 없이 진행 */
      }
      if (cancelled.current) return

      // 순서가 곧 우선순위다. 앞의 것이 먼저 필요해진다.
      const wanted: string[] = []
      if (openingAudioUrl) wanted.push(openingAudioUrl)
      if (clips) {
        wanted.push(...(clips.reaction ?? []).map((clip) => clip.url)) // 인사
        wanted.push(...(clips.idle?.good ?? Object.values(clips.idle ?? {}).flat()).map((clip) => clip.url))
        wanted.push(...(clips.speaking ?? []).map((clip) => clip.url))
      }
      wanted.push(...actionUrls)
      if (isGirlfriend) wanted.push(...(await otherStageIdles(unlockedOthers)))
      if (cancelled.current) return

      // 중복은 뺀다. Set 으로 접으면 순서가 사라져 인사보다 행동을 먼저 받는다.
      const seen = new Set<string>()
      const queue = wanted.filter((url) => url.length > 0 && !seen.has(url) && seen.add(url))
      if (queue.length === 0) {
        await holdRemaining()
        return
      }

      // **한 편씩 받는다.** 마감을 넘기면 못 받은 것은 뒤에서 계속 받는다.
      const cap = isGirlfriend ? CONNECT_GIRLFRIEND_MAX_WAIT_MS : CONNECT_MAX_WAIT_MS
      const deadline = started + cap
      for (const url of queue) {
        if (cancelled.current) return
        if (performance.now() >= deadline) break
        if (callMediaCache.isCached(url)) continue
        await callMediaCache.fetchNow(url, Math.max(1000, deadline - performance.now()))
      }
      const leftover = queue.filter((url) => !callMediaCache.isCached(url))
      if (leftover.length > 0) callMediaCache.startDraining(leftover)

      await holdRemaining()
    }

    const run = async () => {
      // 회선과 영상을 **같이** 준비한다. 순서대로 하면 둘을 더한 만큼 기다린다.
      await Promise.all([voice.connect(), prepareMedia()])
      if (cancelled.current) return
      goToCall()
    }

    void run()
    return () => {
      cancelled.current = true
      controller.abort()
      // StrictMode 의 setup→cleanup→setup 재생에서 방금 연 세션을 죽이지 않게, 넘겨진 게 아닐 때만 닫는다.
      if (!claimed) {
        callMediaCache.stopDraining()
        voice.close()
      } else {
        window.setTimeout(() => voiceSessionHandoff.discard(handoffKey), 0)
      }
    }
  }, [characterId, directSuffix, isGirlfriend, navigate, numericId, stageIndex])

  return (
    <div className="connecting" data-theme="dark">
      <div className="connecting__backdrop">
        {photoUrl && <img src={photoUrl} alt="" />}
        <div className="connecting__backdrop-scrim" />
      </div>

      <div className="connecting__body">
        <div className="connecting__avatar">
          <span className="connecting__pulse" />
          <Avatar url={photoUrl} name={name} size={136} ring="white" />
        </div>

        <h1 className="connecting__name">{name}</h1>
        <p className="connecting__status">연결 중{'.'.repeat(dots)}</p>
        {stageName && <span className="connecting__stage">{stageName}</span>}
      </div>

      <button
        type="button"
        className="connecting__cancel"
        aria-label="통화 취소"
        onClick={() => {
          cancelled.current = true
          navigate(-1)
        }}
      >
        <Icon name="close" size={24} bold />
      </button>
    </div>
  )
}

import { useEffect, useRef, useState } from 'react'
import { useNavigate, useParams, useSearchParams } from 'react-router-dom'
import { Avatar } from '../../components/Avatar'
import { Icon } from '../../components/Icon'
import { callApi } from '../../api/callApi'
import { characterApi } from '../../api/characterApi'
import { callMediaCache } from '../../call/media/callMediaCache'
import {
  CONNECT_CACHE_POLL_MS,
  CONNECT_DOTS_INTERVAL_MS,
  CONNECT_MAX_WAIT_MS,
  CONNECT_MIN_WAIT_MS,
} from '../../config/constants'
import { allCallStages } from '../../domain/callStage'
import { useStageStore } from '../../stores/stageStore'
import './CallConnectingPage.css'

/**
 * 통화 연결 화면. iOS `CallConnectingView` 대응.
 *
 * 실제 전화가 잠깐 울리는 그 구간을 흉내 내면서, 그 사이에 첫 영상을 받는다.
 *
 * **다운로드 완료를 기다리지 않는다.** idle 한 편이 24MB 까지 가는데 느린 망에서는
 * 몇 분이 걸린다 — 화면을 네트워크에 묶으면 앱이 통째로 멈춘 것처럼 보인다.
 * 최소 2.5초 / 최대 6초만 두고, 못 받았으면 프로필 사진으로 시작한 뒤 도착하는 대로
 * 갈아끼운다.
 *
 * 기다리는 대상은 **good 무드 idle 1편뿐**이다. 발화 영상은 유저가 메시지를 쓰고 응답이
 * 오기까지 최소 15초가 남아 있어서 여기서 붙잡을 이유가 없다(백그라운드로 계속 받는다).
 *
 * 통화 화면으로는 `replace` 로 넘어간다 — history 가 [원래 화면, 픽커, 통화] 가 되어
 * 통화 종료 시 `navigate(-2)` 가 픽커 이전 화면으로 정확히 돌아간다.
 */
export default function CallConnectingPage() {
  const { characterId = '' } = useParams()
  const [searchParams] = useSearchParams()
  const navigate = useNavigate()
  const numericId = Number.parseInt(characterId, 10)
  const stageIndex = Number.parseInt(searchParams.get('stage') ?? '1', 10) || 1
  /** 여자친구 직행(픽커 생략). /video 까지 전달돼 뒤로가기 깊이가 달라진다. */
  const directSuffix = searchParams.get('direct') === '1' ? '&direct=1' : ''

  const reachedStage = useStageStore((state) => {
    const value = state.stages[characterId]
    return value !== undefined && value > 0 ? value : null
  })
  const stage =
    allCallStages(reachedStage).find((item) => item.index === stageIndex) ??
    allCallStages(reachedStage)[0]

  const [name, setName] = useState('')
  const [photoUrl, setPhotoUrl] = useState<string | null>(null)
  const [dots, setDots] = useState(0)
  const cancelled = useRef(false)

  /* -------------------------- 점 애니메이션 -------------------------- */

  useEffect(() => {
    const timer = window.setInterval(
      () => setDots((value) => (value + 1) % 4),
      CONNECT_DOTS_INTERVAL_MS,
    )
    return () => window.clearInterval(timer)
  }, [])

  /* ---------------------------- 준비 ---------------------------- */

  useEffect(() => {
    cancelled.current = false
    const started = performance.now()
    const controller = new AbortController()

    const sleep = (ms: number) => new Promise<void>((resolve) => window.setTimeout(resolve, ms))

    const run = async () => {
      if (!Number.isFinite(numericId)) {
        await sleep(CONNECT_MIN_WAIT_MS)
        if (!cancelled.current)
          navigate(`/call/${characterId}/video?stage=${stageIndex}${directSuffix}`, { replace: true })
        return
      }

      // 사진 먼저 — 배경이 비어 있는 시간을 없앤다.
      try {
        const detail = await characterApi.profile(numericId, controller.signal)
        if (cancelled.current) return
        setName(detail.name ?? '')
        setPhotoUrl(detail.profile_photo_url)
      } catch {
        /* 사진 없이 진행 */
      }

      // 이 단계의 클립 세트. 실패하면 이전 단계 영상이 그대로 돌아
      // '단계를 골랐는데 옛날 영상이 나온다'로 보인다.
      try {
        const clips = await callApi.clips(numericId, stageIndex, controller.signal)
        if (cancelled.current) return

        const goodIdle = (clips.idle?.good ?? Object.values(clips.idle ?? {}).flat())
          .map((clip) => clip.url)
          .filter((url): url is string => Boolean(url))

        // 발화 영상과 나머지 대기 영상은 붙잡지 않는다 — 필요해지는 건 한참 뒤다.
        callMediaCache.prefetch([
          ...(clips.speaking ?? []).map((clip) => clip.url),
          ...goodIdle.slice(1),
        ])

        // 기다리는 건 이 한 편뿐이다.
        const first = goodIdle[0]
        if (first && !callMediaCache.isCached(first)) {
          callMediaCache.prefetch([first])
          const deadline = started + CONNECT_MAX_WAIT_MS
          while (performance.now() < deadline && !callMediaCache.isCached(first)) {
            if (cancelled.current) return
            await sleep(CONNECT_CACHE_POLL_MS)
          }
        }
      } catch {
        /* 클립을 못 받아도 통화는 시작한다 — 화면이 포스터로 시작할 뿐이다 */
      }

      // 최소 대기를 못 채웠으면 그만큼 더 머문다. 즉시 넘어가면 연결됐다는 감각이 없다.
      const remaining = CONNECT_MIN_WAIT_MS - (performance.now() - started)
      if (remaining > 0) await sleep(remaining)
      if (cancelled.current) return

      navigate(`/call/${characterId}/video?stage=${stageIndex}${directSuffix}`, { replace: true })
    }

    void run()
    return () => {
      cancelled.current = true
      controller.abort()
    }
  }, [characterId, directSuffix, navigate, numericId, stageIndex])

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
        <span className="connecting__stage">{stage.name}</span>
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

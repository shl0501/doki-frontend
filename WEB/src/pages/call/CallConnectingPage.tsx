import { useEffect, useRef, useState } from 'react'
import { useNavigate, useParams, useSearchParams } from 'react-router-dom'
import { Icon } from '../../components/Icon'
import { callApi } from '../../api/callApi'
import { characterApi } from '../../api/characterApi'
import type { CallAction, CallClips } from '../../api/types'
import { callConnectEssentials, callConnectQueue } from '../../domain/callConnectQueue'
import { callMediaCache } from '../../call/media/callMediaCache'
import { RtcVoiceSession } from '../../call/rtc/rtcVoiceSession'
import { voiceSessionHandoff } from '../../call/voiceSessionHandoff'
import { CONNECT_DOTS_INTERVAL_MS, CONNECT_MAX_WAIT_MS, CONNECT_MIN_WAIT_MS } from '../../config/constants'
import { connectingPhotoUrl } from '../../domain/callStageCatalog'
import { useSafeBack } from '../../hooks/useSafeBack'
import { useLocale } from '../../i18n/LocaleProvider'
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
 * 영상은 **이번 통화에 고른 단계 것만, 바로 쓰일 순서대로 한 편씩** 받는다: 인사 → 대기(good) →
 * 말하기 → 행동. 단 **기다리는 건 인사와 대기 한 편까지**고, 나머지는 통화에 들어간 뒤 배경 줄이 받는다.
 * 여자친구도 같다 — 다른 단계 영상은 통화에 들어간 뒤 배경 줄이 그 뒤에 붙여 받는다.
 * 한꺼번에 걸면 회선을 나눠 써서 마감까지 하나도 못 끝낸다. 마감(회선·영상 합쳐 10초)을 넘기면 못 받은
 * 것은 스트리밍으로 틀고 남은 것은 배경 줄 앞에서 계속 받는다. 최소 2.5초는 머문다.
 * 연결을 취소하면 이 화면이 걸어 둔 다운로드(스토리부터 이어 온 배경 줄 포함)를 끊는다.
 *
 * 통화 화면으로는 `replace` 로 넘어간다 — history 가 [원래 화면, 픽커, 통화] 가 되어
 * 통화 종료 시 `navigate(-1)` 이 픽커로 돌아간다(여자친구 직행은 [원래 화면, 통화]라 온 자리로).
 */
export default function CallConnectingPage() {
  const { t } = useLocale()
  const { characterId = '' } = useParams()
  const [searchParams] = useSearchParams()
  const navigate = useNavigate()
  const numericId = Number.parseInt(characterId, 10)
  const stageIndex = Number.parseInt(searchParams.get('stage') ?? '1', 10) || 1
  const directSuffix = searchParams.get('direct') === '1' ? '&direct=1' : ''
  const safeBack = useSafeBack(directSuffix ? '/chat' : `/call/${characterId}/stage`)

  const [name, setName] = useState('')
  const [photoUrl, setPhotoUrl] = useState<string | null>(null)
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
    const deadline = started + CONNECT_MAX_WAIT_MS
    const controller = new AbortController()
    const sleep = (ms: number) => new Promise<void>((resolve) => window.setTimeout(resolve, ms))
    const untilDeadline = () => sleep(Math.max(0, deadline - performance.now()))

    // 통화마다 새 회선이다. 지난 통화의 client_id 를 물려 쓰면 서버가 옛 세션으로 소리를 쏜다.
    const voice = new RtcVoiceSession()
    const handoffKey = voiceSessionHandoff.makeKey(characterId, stageIndex)
    let claimed = false
    /** 통화로 넘어가지 않고 이 화면이 내려갔다(취소·뒤로가기). 통화로 넘어간 뒤의 정리와 구분한다. */
    let aborted = false
    /** 이 화면이 받으려던 것. 취소하면 받던 것을 끊는다. */
    let connectQueue: string[] = []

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

    const prepareMedia = async () => {
      if (!Number.isFinite(numericId)) return

      // 사진 먼저 — 배경이 비어 있는 시간을 없앤다.
      try {
        const detail = await characterApi.profile(numericId, controller.signal)
        if (aborted) return
        setName(detail.name ?? '')
        // 고른 단계의 사진. 프로필 사진은 그 단계 사진이 없을 때만 — 다른 단계 의상이 번쩍인다.
        setPhotoUrl(connectingPhotoUrl(detail, stageIndex))
      } catch {
        /* 사진 없이 진행 */
      }

      // 클립 세트와 특별 행동 목록은 서로 기다릴 이유가 없어 함께 받는다.
      // 못 받아도 통화는 시작한다 — 화면이 포스터로 시작할 뿐이다.
      const [clips, actions] = await Promise.all([
        callApi.clips(numericId, stageIndex, controller.signal).catch((): CallClips | null => null),
        callApi.actions(numericId, stageIndex, controller.signal).catch((): CallAction[] => []),
      ])
      if (aborted) return

      // 이번 단계에서 **바로 쓰일 영상**을 받는다 — 인사 → 대기 → 말하기 → 특별 행동(iOS·앱과
      // 같다). 감정 클립 카탈로그는 수십 편·수백 MB라 받지 않는다. 서버가 고른 한 편을 재생
      // 직전에 fetchNow 한다. 중복은 뺀다(Set 으로 접으면 순서가 사라진다).
      const seen = new Set<string>()
      const queue = callConnectQueue(clips, actions).filter((url) => url.length > 0 && !seen.has(url) && seen.add(url))
      connectQueue = queue
      if (queue.length === 0) return

      // **한 편씩 받는다.** 기다리는 건 인사·대기까지 — 그것만 있으면 통화를 열 수 있다. 말하기·행동은
      // 첫 대답까지 몇 초가 남아 통화 중에 받아도 된다. 한 편의 기다림도 마감까지만.
      const essentials = new Set(callConnectEssentials(clips))
      for (const url of queue) {
        if (aborted) return
        if ([...essentials].every((wanted) => callMediaCache.isCached(wanted))) break
        const left = deadline - performance.now()
        if (left <= 0) break
        if (callMediaCache.isCached(url)) continue
        await callMediaCache.fetchNow(url, left)
      }
      if (aborted) return
      // 못 받은 것(기다리지 않은 것 포함)은 **배경 줄 앞에** 넘긴다. 통화 화면은 이 뒤에 나머지를 붙인다 —
      // 같은 파일을 두 줄이 따로 받지 않는다.
      const leftover = queue.filter((url) => !callMediaCache.isCached(url))
      if (leftover.length > 0) callMediaCache.appendDraining(leftover)
    }

    const run = async () => {
      // 회선과 영상을 **같이** 준비한다. 순서대로 하면 둘을 더한 만큼 기다린다.
      // 둘 다 같은 마감까지만 기다린다 — 연결 화면 전체가 10초를 넘지 않는다. 회선이 늦으면 통화 화면이 이어서 연다.
      await Promise.race([Promise.all([voice.connect(), prepareMedia()]), untilDeadline()])
      if (cancelled.current || aborted) return
      await holdRemaining()
      if (cancelled.current || aborted) return
      goToCall()
    }

    void run()
    return () => {
      cancelled.current = true
      // StrictMode 의 setup→cleanup→setup 재생에서 방금 연 세션을 죽이지 않게, 넘겨진 게 아닐 때만 닫는다.
      if (!claimed) {
        // 취소. 이 화면이 받던 것과 스토리부터 이어 온 배경 줄을 끊는다.
        aborted = true
        controller.abort()
        callMediaCache.stopDraining()
        callMediaCache.cancel(connectQueue)
        voice.close()
      } else {
        // 통화로 넘어갔다. 남은 영상은 배경 줄이 계속 받는다.
        window.setTimeout(() => voiceSessionHandoff.discard(handoffKey), 0)
      }
    }
  }, [characterId, directSuffix, navigate, numericId, stageIndex])

  return (
    <div className="connecting">
      <header className="connecting__header"><Icon name="videocam" size={20} /><span>{t('common.videoCall')}</span></header>
      <div className="connecting__body">
        <div className="connecting__portrait">
          {photoUrl ? <img src={photoUrl} alt="" /> : <Icon name="person" size={48} />}
        </div>
        <div className="connecting__details">
          <p className="connecting__eyebrow">CONNECTING</p>
          <h1 className="connecting__name">{name || t('call.connecting.wait')}</h1>
          <div className="connecting__progress" aria-hidden="true"><span /></div>
          <p className="connecting__status" role="status">{t('call.connecting.status')}{'.'.repeat(dots)}</p>
          <p className="connecting__note">{t('call.connecting.preparing')}<br />{t('call.connecting.soon')}</p>
          <button
            type="button"
            className="connecting__cancel"
            aria-label={t('call.connecting.cancelAria')}
            onClick={() => {
              cancelled.current = true
              safeBack()
            }}
          >
            <Icon name="call_end" size={19} filled />{t('call.connecting.cancel')}
          </button>
        </div>
      </div>
    </div>
  )
}

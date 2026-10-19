import { useCallback, useEffect, useRef, useState } from 'react'
import { nextIdleIndex } from '../idlePool'
import './CallVideoStage.css'

const OVERLAY_CROSSFADE_MS = 120

interface OverlayLayer {
  id: number
  url: string
  ready: boolean
}

/**
 * 통화 화면의 영상 무대. iOS `CallSessionVideoPlayerView` + 오버레이 조합의 웹판.
 *
 * 두 영상 층을 **겹쳐 둔다**:
 *   ① idle `<video>`  — 현재 무드 풀을 무한 순환(ended 마다 다음 인덱스)
 *   ② 오버레이 `<video>` — 감정/행동 클립. opacity 0 으로 **미리 마운트**했다가 즉시 전환
 *
 * 통화 중에는 정지 이미지를 깔지 않는다. 프로필·단계 사진은 영상과 의상/장소가
 * 다르고, Chrome의 큰 비디오 합성 레이어 뒤에 남으면 이전 캐릭터 사진이 조각난 채
 * 비치는 문제가 있었다. 첫 프레임 전의 짧은 순간은 검은 배경으로 둔다.
 *
 * ③을 미리 마운트하는 게 핵심이다. 바꿀 때 요소를 새로 만들면 그때부터 8MB 를 열어서
 * 첫 프레임까지 검은 화면이 남는다. 답변이 오는 즉시 물려 두면 교체 순간에는
 * 보이기와 재생만 바꾸면 된다.
 *
 * 오버레이는 두 겹을 잠깐 유지한다. 새 URL의 첫 디코딩 프레임이 실제로 나온 뒤에만
 * 위로 올리고, 그때 이전 레이어를 짧게 걷는다. URL을 받자마자 기존 레이어를 지우면
 * 브라우저가 새 디코더를 준비하는 동안 검은 프레임이 보여 전환이 끊겨 보인다.
 */
interface CallVideoStageProps {
  /** 현재 무드의 대기 영상들(재생용 URL). 비면 검은 배경만 보인다. */
  idleUrls: string[]
  /** 지금 물려 둔 오버레이 클립. 대기 중이어도 값이 있다. */
  overlayUrl: string | null
  /** 실제로 트는 중인가. false 면 물려만 두고 안 보인다. */
  overlayPlaying: boolean
  overlayRate: number
  /** 대기 영상 배속 — 캐릭터마다 다르다(원격 설정 `call.video_rate`). */
  idleRate: number
  muted: boolean
  onOverlayReady: () => void
  onOverlayEnded: () => void
}

export function CallVideoStage({
  idleUrls,
  overlayUrl,
  overlayPlaying,
  overlayRate,
  idleRate,
  muted,
  onOverlayReady,
  onOverlayEnded,
}: CallVideoStageProps) {
  const idleRef = useRef<HTMLVideoElement | null>(null)
  const nextOverlayId = useRef(0)
  const requestedOverlayUrl = useRef<string | null>(null)
  const targetOverlayId = useRef<number | null>(null)
  const activeOverlayIdRef = useRef<number | null>(null)
  const overlayTarget = useRef({ url: overlayUrl, playing: overlayPlaying })
  const [overlayLayers, setOverlayLayers] = useState<OverlayLayer[]>([])
  const [activeOverlayId, setActiveOverlayIdState] = useState<number | null>(null)
  const [targetOverlayIdState, setTargetOverlayIdState] = useState<number | null>(null)

  useEffect(() => {
    overlayTarget.current = { url: overlayUrl, playing: overlayPlaying }
  }, [overlayPlaying, overlayUrl])

  const setActiveOverlayId = useCallback((id: number | null) => {
    activeOverlayIdRef.current = id
    setActiveOverlayIdState(id)
  }, [])

  /*
   * 무드가 바뀌면 풀이 통째로 갈리고 순환은 처음부터 돈다.
   * effect 로 되돌리면 한 프레임 동안 옛 인덱스로 그려진다 — 렌더 중에 맞춘다
   * (React 가 권하는 "prop 이 바뀌면 state 조정" 패턴).
   */
  const [idle, setIdle] = useState<{ pool: string[]; index: number }>({
    pool: idleUrls,
    index: 0,
  })
  // 풀이 바뀌어도(받아 둔 대기 영상이 늘어남) 지금 틀던 편이 있으면 그 자리를 지킨다.
  // 처음으로 되돌리면 플레이어를 새로 열어 검게 깜빡인다. 무드가 바뀌면 처음부터다.
  if (idle.pool !== idleUrls) setIdle({ pool: idleUrls, index: nextIdleIndex(idle.pool, idle.index, idleUrls) })

  const idleSrc = idleUrls.length > 0 ? idleUrls[idle.index % idleUrls.length] : null

  useEffect(() => {
    const video = idleRef.current
    if (!video || !idleSrc) return
    video.playbackRate = idleRate
    void video.play().catch(() => {
      /* 자동재생 거절 — 통화는 사용자 제스처 뒤라 보통 여기 안 온다 */
    })
  }, [idleSrc, idleRate])

  /* URL이 바뀌어도 현재 보이는 레이어는 새 레이어의 첫 프레임 전까지 남겨 둔다. */
  useEffect(() => {
    if (requestedOverlayUrl.current === overlayUrl) return
    requestedOverlayUrl.current = overlayUrl

    if (!overlayUrl) {
      targetOverlayId.current = null
      setTargetOverlayIdState(null)
      setActiveOverlayId(null)
      return
    }

    const id = ++nextOverlayId.current
    targetOverlayId.current = id
    setTargetOverlayIdState(id)
    setOverlayLayers((current) => {
      const active = current.find((layer) => layer.id === activeOverlayIdRef.current)
      const next = { id, url: overlayUrl, ready: false }
      return active ? [active, next] : [next]
    })
  }, [overlayUrl, setActiveOverlayId])

  /* 준비된 대상만 활성화한다. 준비 전에는 이전 오버레이 또는 idle이 계속 보인다. */
  useEffect(() => {
    if (!overlayUrl || !overlayPlaying) {
      setActiveOverlayId(null)
      return
    }
    const target = overlayLayers.find((layer) => layer.id === targetOverlayId.current)
    if (target?.ready) setActiveOverlayId(target.id)
  }, [overlayLayers, overlayPlaying, overlayUrl, setActiveOverlayId])

  /* 교차 전환이 끝난 레이어만 정리한다. 숨겨 둔 현재 대상은 재생 전이어도 유지한다. */
  useEffect(() => {
    const timer = window.setTimeout(() => {
      setOverlayLayers((current) => current.filter((layer) => (
        layer.id === activeOverlayId || layer.id === targetOverlayIdState
      )))
    }, OVERLAY_CROSSFADE_MS + 40)
    return () => window.clearTimeout(timer)
  }, [activeOverlayId, targetOverlayIdState])

  const handleOverlayMediaReady = useCallback((id: number, url: string) => {
    if (id !== targetOverlayId.current || overlayTarget.current.url !== url) return
    onOverlayReady()
  }, [onOverlayReady])

  const handleOverlayFirstFrame = useCallback((id: number, url: string) => {
    setOverlayLayers((current) => current.map((layer) => (
      layer.id === id ? { ...layer, ready: true } : layer
    )))
    if (
      id === targetOverlayId.current
      && overlayTarget.current.url === url
      && overlayTarget.current.playing
    ) {
      setActiveOverlayId(id)
    }
  }, [setActiveOverlayId])

  const handleOverlayError = useCallback((id: number, url: string, mediaError: number | null) => {
    if (import.meta.env.DEV) console.warn('[call:video]', { event: 'error', src: url, mediaError })
    if (id !== targetOverlayId.current || overlayTarget.current.url !== url) return
    targetOverlayId.current = null
    setTargetOverlayIdState(null)
    setActiveOverlayId(null)
    onOverlayEnded()
  }, [onOverlayEnded, setActiveOverlayId])

  const handleOverlayLayerEnded = useCallback((id: number, url: string) => {
    if (id !== targetOverlayId.current || overlayTarget.current.url !== url) return
    onOverlayEnded()
  }, [onOverlayEnded])

  return (
    <div className="call-stage">
      {idleSrc && (
        <video
          key={idleSrc}
          ref={idleRef}
          className="call-stage__idle"
          src={idleSrc}
          muted={muted}
          playsInline
          autoPlay
          loop={idleUrls.length === 1}
          preload="auto"
          disablePictureInPicture
          onEnded={() => setIdle((current) => ({ ...current, index: current.index + 1 }))}
        />
      )}

      {overlayLayers.map((layer) => (
        <OverlayVideoLayer
          key={layer.id}
          layer={layer}
          isTarget={layer.id === targetOverlayIdState}
          isActive={layer.id === activeOverlayId}
          shouldPlay={overlayPlaying && (layer.id === targetOverlayIdState || layer.id === activeOverlayId)}
          rate={overlayRate}
          muted={muted}
          onMediaReady={handleOverlayMediaReady}
          onFirstFrame={handleOverlayFirstFrame}
          onEnded={handleOverlayLayerEnded}
          onError={handleOverlayError}
        />
      ))}
    </div>
  )
}

interface OverlayVideoLayerProps {
  layer: OverlayLayer
  isTarget: boolean
  isActive: boolean
  shouldPlay: boolean
  rate: number
  muted: boolean
  onMediaReady: (id: number, url: string) => void
  onFirstFrame: (id: number, url: string) => void
  onEnded: (id: number, url: string) => void
  onError: (id: number, url: string, mediaError: number | null) => void
}

function OverlayVideoLayer({
  layer,
  isTarget,
  isActive,
  shouldPlay,
  rate,
  muted,
  onMediaReady,
  onFirstFrame,
  onEnded,
  onError,
}: OverlayVideoLayerProps) {
  const videoRef = useRef<HTMLVideoElement | null>(null)
  const frameCallback = useRef<number | null>(null)
  const mediaReadyReported = useRef(false)
  const firstFrameReported = useRef(false)

  const reportFirstFrame = useCallback(() => {
    if (firstFrameReported.current) return
    firstFrameReported.current = true
    frameCallback.current = null
    if (import.meta.env.DEV) console.info('[call:video]', { event: 'first-frame', src: layer.url })
    onFirstFrame(layer.id, layer.url)
  }, [layer.id, layer.url, onFirstFrame])

  const watchFirstFrame = useCallback(() => {
    const video = videoRef.current
    if (!video || firstFrameReported.current || frameCallback.current !== null) return
    if (typeof video.requestVideoFrameCallback === 'function') {
      frameCallback.current = video.requestVideoFrameCallback(() => reportFirstFrame())
      return
    }
    // 구형 브라우저는 디코딩된 현재 프레임을 알 수 없으므로 loadeddata를 최선의 기준으로 쓴다.
    if (video.readyState >= HTMLMediaElement.HAVE_CURRENT_DATA) reportFirstFrame()
  }, [reportFirstFrame])

  useEffect(() => {
    const video = videoRef.current
    if (!video) return
    video.playbackRate = rate
  }, [rate])

  useEffect(() => {
    const video = videoRef.current
    if (!video) return
    if (shouldPlay) {
      void video.play().then(watchFirstFrame).catch((error: unknown) => {
        if (import.meta.env.DEV) console.warn('[call:video]', { event: 'play-rejected', src: layer.url, error })
      })
    } else {
      video.pause()
    }
  }, [layer.url, shouldPlay, watchFirstFrame])

  useEffect(() => () => {
    const video = videoRef.current
    if (video && frameCallback.current !== null && typeof video.cancelVideoFrameCallback === 'function') {
      video.cancelVideoFrameCallback(frameCallback.current)
    }
  }, [])

  return (
    <video
      ref={videoRef}
      className={`call-stage__overlay${isActive ? ' is-active' : ''}`}
      src={layer.url}
      muted={muted}
      playsInline
      preload="auto"
      disablePictureInPicture
      onLoadedData={() => {
        if (!mediaReadyReported.current) {
          mediaReadyReported.current = true
          if (import.meta.env.DEV) console.info('[call:video]', { event: 'loaded', src: layer.url })
          onMediaReady(layer.id, layer.url)
        }
        watchFirstFrame()
      }}
      onPlaying={watchFirstFrame}
      onError={(event) => onError(layer.id, layer.url, event.currentTarget.error?.code ?? null)}
      onEnded={() => onEnded(layer.id, layer.url)}
      aria-hidden={!isTarget && !isActive}
    />
  )
}

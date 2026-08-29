import { useEffect, useRef, useState } from 'react'
import './CallVideoStage.css'

/**
 * 통화 화면의 영상 무대. iOS `CallSessionVideoPlayerView` + 오버레이 조합의 웹판.
 *
 * 세 층을 **겹쳐 둔다**:
 *   ① 포스터 `<img>`  — 첫 프레임 전까지 검은 화면이 없게 한다
 *   ② idle `<video>`  — 현재 무드 풀을 무한 순환(ended 마다 다음 인덱스)
 *   ③ 오버레이 `<video>` — 감정/행동 클립. opacity 0 으로 **미리 마운트**했다가 크로스페이드
 *
 * ③을 미리 마운트하는 게 핵심이다. 바꿀 때 요소를 새로 만들면 그때부터 8MB 를 열어서
 * 첫 프레임까지 검은 화면이 남는다. 답변이 오는 즉시 물려 두면 교체 순간에는
 * 보이기와 재생만 바꾸면 된다.
 *
 * `key={overlayUrl}` 로 주소가 바뀔 때만 요소를 새로 만든다 — 재사용하면 옛 영상이 나온다.
 */
interface CallVideoStageProps {
  posterUrl: string | null
  /** 현재 무드의 대기 영상들(재생용 URL). 비면 포스터만 보인다. */
  idleUrls: string[]
  /** 지금 물려 둔 오버레이 클립. 대기 중이어도 값이 있다. */
  overlayUrl: string | null
  /** 실제로 트는 중인가. false 면 물려만 두고 안 보인다. */
  overlayPlaying: boolean
  overlayRate: number
  muted: boolean
  onOverlayEnded: () => void
}

export function CallVideoStage({
  posterUrl,
  idleUrls,
  overlayUrl,
  overlayPlaying,
  overlayRate,
  muted,
  onOverlayEnded,
}: CallVideoStageProps) {
  const idleRef = useRef<HTMLVideoElement | null>(null)
  const overlayRef = useRef<HTMLVideoElement | null>(null)

  /*
   * 무드가 바뀌면 풀이 통째로 갈리고 순환은 처음부터 돈다.
   * effect 로 되돌리면 한 프레임 동안 옛 인덱스로 그려진다 — 렌더 중에 맞춘다
   * (React 가 권하는 "prop 이 바뀌면 state 조정" 패턴).
   */
  const [idle, setIdle] = useState<{ pool: string[]; index: number }>({
    pool: idleUrls,
    index: 0,
  })
  if (idle.pool !== idleUrls) setIdle({ pool: idleUrls, index: 0 })

  const idleSrc = idleUrls.length > 0 ? idleUrls[idle.index % idleUrls.length] : null

  useEffect(() => {
    const video = idleRef.current
    if (!video || !idleSrc) return
    void video.play().catch(() => {
      /* 자동재생 거절 — 통화는 사용자 제스처 뒤라 보통 여기 안 온다 */
    })
  }, [idleSrc])

  useEffect(() => {
    const video = overlayRef.current
    if (!video) return
    video.playbackRate = overlayRate
    if (overlayPlaying) {
      video.currentTime = 0
      void video.play().catch(() => {})
    } else {
      video.pause()
    }
  }, [overlayPlaying, overlayRate, overlayUrl])

  return (
    <div className="call-stage">
      {posterUrl && <img className="call-stage__poster" src={posterUrl} alt="" />}

      {idleSrc && (
        <video
          key={idleSrc}
          ref={idleRef}
          className="call-stage__idle"
          src={idleSrc}
          muted={muted}
          playsInline
          autoPlay
          preload="auto"
          disablePictureInPicture
          onEnded={() => setIdle((current) => ({ ...current, index: current.index + 1 }))}
        />
      )}

      {overlayUrl && (
        <video
          key={overlayUrl}
          ref={overlayRef}
          className="call-stage__overlay"
          style={{ opacity: overlayPlaying ? 1 : 0 }}
          src={overlayUrl}
          muted={muted}
          playsInline
          preload="auto"
          disablePictureInPicture
          onEnded={onOverlayEnded}
        />
      )}
    </div>
  )
}

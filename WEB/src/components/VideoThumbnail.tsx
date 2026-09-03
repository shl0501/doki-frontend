import { useEffect, useRef, useState } from 'react'
import { THUMB_RETRY_ATTEMPTS, THUMB_RETRY_BASE_MS } from '../config/constants'
import './VideoThumbnail.css'

/**
 * 격자 한 칸의 정지 그림. iOS `VideoThumbnailView` 대응.
 *
 * 썸네일이 있으면 그림 한 장만 받는다. 없으면 `<video preload="metadata">` 로 첫 프레임을
 * 뽑되 **재생하지 않는다** — 목록 화면에서 영상 여러 개를 열면 정작 누른 영상이 밀린다.
 *
 * 원격 영상에서 첫 프레임을 뽑는 건 자주 실패한다(여러 칸이 한꺼번에 받으면 밀린다). 예전에는
 * 실패하면 그걸로 끝이라 그 칸만 영영 색 배경으로 남았다 — 그래서 4번 더, 점점 뜸하게(1/2/4/8s)
 * 다시 시도한다(iOS 와 같은 규칙).
 *
 * 둘 다 없으면 hue 기반 그라데이션. 여기서는 실제 인물이 아니라 자리 표시라 색을 써도
 * '엉뚱한 사람이 보이는' 문제가 없다.
 */
interface VideoThumbnailProps {
  thumbnailUrl?: string | null
  videoUrl?: string | null
  hue?: number
  className?: string
}

export function VideoThumbnail({ thumbnailUrl, videoUrl, hue = 0.6, className }: VideoThumbnailProps) {
  const [imageFailed, setImageFailed] = useState(false)
  const [attempt, setAttempt] = useState(0)
  const [videoGaveUp, setVideoGaveUp] = useState(false)
  const retryTimer = useRef<number | null>(null)

  useEffect(
    () => () => {
      if (retryTimer.current !== null) window.clearTimeout(retryTimer.current)
    },
    [],
  )

  const onVideoError = () => {
    if (attempt >= THUMB_RETRY_ATTEMPTS) {
      setVideoGaveUp(true)
      return
    }
    // 실패는 대개 회선이 붐벼서다. 점점 뜸하게 다시 묻는다.
    retryTimer.current = window.setTimeout(() => {
      retryTimer.current = null
      setAttempt((value) => value + 1)
    }, THUMB_RETRY_BASE_MS * 2 ** attempt)
  }

  if (thumbnailUrl && !imageFailed) {
    return (
      <img
        className={`video-thumb${className ? ` ${className}` : ''}`}
        src={thumbnailUrl}
        alt=""
        loading="lazy"
        decoding="async"
        onError={() => setImageFailed(true)}
      />
    )
  }

  if (videoUrl && !videoGaveUp) {
    return (
      <video
        // 재시도마다 요소를 새로 만든다 — 같은 요소에 같은 src 를 다시 물려도 브라우저가 다시 안 받는다.
        key={attempt}
        className={`video-thumb${className ? ` ${className}` : ''}`}
        src={`${videoUrl}#t=0.1`}
        preload="metadata"
        muted
        playsInline
        tabIndex={-1}
        onError={onVideoError}
      />
    )
  }

  return (
    <div
      className={`video-thumb video-thumb--empty${className ? ` ${className}` : ''}`}
      style={{
        background: `linear-gradient(135deg, hsl(${hue * 360} 55% 42%), hsl(${(hue + 0.06) * 360} 70% 20%))`,
      }}
    />
  )
}

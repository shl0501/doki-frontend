import { useState } from 'react'
import './VideoThumbnail.css'

/**
 * 격자 한 칸의 정지 그림. iOS `VideoThumbnailView` 대응.
 *
 * 썸네일이 있으면 그림 한 장만 받는다. 없으면 `<video preload="metadata">` 로 첫 프레임을
 * 뽑되 **재생하지 않는다** — 목록 화면에서 영상 여러 개를 열면 정작 누른 영상이 밀린다.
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

export function VideoThumbnail({
  thumbnailUrl,
  videoUrl,
  hue = 0.6,
  className,
}: VideoThumbnailProps) {
  const [failed, setFailed] = useState(false)

  if (thumbnailUrl && !failed) {
    return (
      <img
        className={`video-thumb${className ? ` ${className}` : ''}`}
        src={thumbnailUrl}
        alt=""
        loading="lazy"
        decoding="async"
        onError={() => setFailed(true)}
      />
    )
  }

  if (videoUrl) {
    return (
      <video
        className={`video-thumb${className ? ` ${className}` : ''}`}
        src={`${videoUrl}#t=0.1`}
        preload="metadata"
        muted
        playsInline
        tabIndex={-1}
      />
    )
  }

  return (
    <div
      className={`video-thumb video-thumb--empty${className ? ` ${className}` : ''}`}
      style={{
        background: `linear-gradient(135deg, hsl(${hue * 360} 55% 42%), hsl(${
          (hue + 0.06) * 360
        } 70% 20%))`,
      }}
    />
  )
}

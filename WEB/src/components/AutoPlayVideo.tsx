import { useEffect, useRef, useState } from 'react'
import { SHORTS_TALL_RATIO } from '../config/constants'

/**
 * 자동재생 정책을 지키는 `<video>`.
 *
 * 브라우저는 사용자 제스처 없이 **소리 나는** 재생을 막는다. 그래서 이 컴포넌트는
 * 항상 `muted` + `playsInline` 로 시작하고, 소리는 화면이 명시적으로 켤 때만 연다.
 * `play()` 가 거절돼도 던지지 않는다 — 거절은 정상 경로다.
 *
 * `isPlaying` 과 `isPaused` 를 나눈 이유는 iOS 와 같다:
 *   - isPlaying=false → 화면을 벗어남. 다시 오면 **처음부터** 튼다.
 *   - isPaused=true   → 눌러서 멈춤. 풀면 **그 자리에서** 이어진다.
 * 둘을 한 값으로 합치면 탭 재개가 '새로 보러 온 것'으로 읽혀 되감긴다.
 *
 * `fit="adaptive"` 는 iOS `adaptiveGravity` 다 — 세로가 가로의 1.6배 이상이면 꽉 채우고(cover),
 * 정사각·가로는 통째로 보여 준다(contain). 꽉 채우면 얼굴까지 잘려 나간다. 숏츠는 e76cddd 이후
 * `contain` 고정이라(잘린 부분이 노치·상태바에 걸린다) 지금 쓰는 화면은 없지만, iOS 가 매개변수를
 * 남긴 것과 같이 남겨 둔다.
 */
interface AutoPlayVideoProps {
  src: string | null | undefined
  isPlaying: boolean
  isPaused?: boolean
  muted?: boolean
  loop?: boolean
  poster?: string | null
  /** 'cover' = 꽉 채움(통화), 'contain' = 전체 보이기(숏츠·갤러리 뷰어), 'adaptive' = 비율 보고 결정(현재 미사용) */
  fit?: 'cover' | 'contain' | 'adaptive'
  /** active+1 프리로드처럼 미리 받아 두게 할 때 'auto'. */
  preload?: 'none' | 'metadata' | 'auto'
  playbackRate?: number
  className?: string
  style?: React.CSSProperties
  onEnded?: () => void
  onCanPlay?: () => void
  onError?: () => void
  onTimeUpdate?: (current: number, duration: number) => void
  /** 스크럽바 시킹처럼 요소를 직접 만져야 하는 화면이 잡는 ref. */
  videoRef?: React.RefObject<HTMLVideoElement | null>
}

export function AutoPlayVideo({
  src,
  isPlaying,
  isPaused = false,
  muted = true,
  loop = false,
  poster,
  fit = 'cover',
  preload = 'metadata',
  playbackRate = 1,
  className,
  style,
  onEnded,
  onCanPlay,
  onError,
  onTimeUpdate,
  videoRef,
}: AutoPlayVideoProps) {
  const ref = useRef<HTMLVideoElement | null>(null)
  /** adaptive 판정 결과. src 가 바뀌면 cover 로 되돌린다. */
  const [adaptiveFit, setAdaptiveFit] = useState<'cover' | 'contain'>('cover')
  const [fitSrc, setFitSrc] = useState(src)
  if (fitSrc !== src) {
    setFitSrc(src)
    setAdaptiveFit('cover')
  }

  // 화면을 벗어났다 돌아오면 처음부터. 들어와 있는 동안의 일시정지는 자리를 지킨다.
  useEffect(() => {
    const video = ref.current
    if (!video) return
    if (!isPlaying) {
      video.pause()
      // currentTime 을 여기서 0 으로 되돌린다 — 다시 활성이 될 때 첫 프레임부터 돈다.
      try {
        video.currentTime = 0
      } catch {
        /* 아직 메타데이터가 없으면 무시 */
      }
      return
    }
    if (isPaused) {
      video.pause()
      return
    }
    void video.play().catch(() => {
      /* 자동재생 거절은 정상 경로다. 화면이 언뮤트 버튼으로 안내한다. */
    })
  }, [isPlaying, isPaused, src])

  useEffect(() => {
    const video = ref.current
    if (!video) return
    video.muted = muted
    // muted 를 끄는 순간 재생이 멈출 수 있다(정책). 다시 밀어 준다.
    if (isPlaying && !isPaused) {
      void video.play().catch(() => {})
    }
  }, [muted, isPlaying, isPaused])

  useEffect(() => {
    const video = ref.current
    if (video) video.playbackRate = playbackRate
  }, [playbackRate, src])

  const objectFit = fit === 'adaptive' ? adaptiveFit : fit

  return (
    <video
      ref={(node) => {
        ref.current = node
        if (videoRef) videoRef.current = node
      }}
      src={src ?? undefined}
      poster={poster ?? undefined}
      muted={muted}
      loop={loop}
      playsInline
      preload={preload}
      disablePictureInPicture
      className={className}
      style={{ width: '100%', height: '100%', objectFit, ...style }}
      onEnded={onEnded}
      onCanPlay={onCanPlay}
      onError={onError}
      onLoadedMetadata={
        fit === 'adaptive'
          ? (event) => {
              const video = event.currentTarget
              if (video.videoWidth > 0 && video.videoHeight > 0) {
                setAdaptiveFit(video.videoHeight / video.videoWidth >= SHORTS_TALL_RATIO ? 'cover' : 'contain')
              }
            }
          : undefined
      }
      onTimeUpdate={
        onTimeUpdate
          ? (event) => {
              const video = event.currentTarget
              onTimeUpdate(video.currentTime, Number.isFinite(video.duration) ? video.duration : 0)
            }
          : undefined
      }
    />
  )
}

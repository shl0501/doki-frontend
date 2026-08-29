import { useEffect, useRef, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { AutoPlayVideo } from '../../components/AutoPlayVideo'
import { Avatar } from '../../components/Avatar'
import { HeartBurst } from '../../components/HeartBurst'
import { Icon } from '../../components/Icon'
import { VideoScrubBar } from '../../components/VideoScrubBar'
import { useDoubleTap } from '../../hooks/useDoubleTap'
import { shortPlaybackUrl, type ShortItem } from '../../domain/shortItem'

/**
 * 숏츠 한 편(순수 표현). iOS `ShortPageView` 대응.
 *
 * `isActive` 와 `isPaused` 를 나눠 넘기는 이유는 AutoPlayVideo 주석에 있다 —
 * 화면을 벗어났다 오면 처음부터, 탭으로 멈췄다 풀면 그 자리에서.
 */
interface ShortPageProps {
  item: ShortItem
  isActive: boolean
  /** 다음 편은 미리 받아 둔다. 넘기는 순간 기다림 없이 시작한다. */
  shouldPreload: boolean
  isLiked: boolean
  isMuted: boolean
  onLike: () => void
  onToggleMute: () => void
}

export function ShortPage({
  item,
  isActive,
  shouldPreload,
  isLiked,
  isMuted,
  onLike,
  onToggleMute,
}: ShortPageProps) {
  const navigate = useNavigate()
  const [pausedByTap, setPausedByTap] = useState(false)
  const [burst, setBurst] = useState(0)
  const [scrubbing, setScrubbing] = useState(false)
  const [time, setTime] = useState({ current: 0, duration: 0 })
  /** 일시정지 글리프는 잠깐만 보인다 — 0.7초 뒤 사라진다(iOS PausedIndicator). */
  const [showPausedGlyph, setShowPausedGlyph] = useState(false)
  const video = useRef<HTMLVideoElement | null>(null)

  const src = shortPlaybackUrl(item)

  useEffect(() => {
    if (!pausedByTap) {
      setShowPausedGlyph(false)
      return
    }
    setShowPausedGlyph(true)
    const id = window.setTimeout(() => setShowPausedGlyph(false), 700)
    return () => window.clearTimeout(id)
  }, [pausedByTap])

  const onSurfaceTap = useDoubleTap(
    () => {
      // 더블탭은 켜기만. 이미 좋아요면 연출만 튄다.
      if (!isLiked) onLike()
      setBurst((value) => value + 1)
    },
    () => {
      if (!isActive || !src) return
      setPausedByTap((value) => !value)
    },
  )

  const openCharacter = () => {
    if (item.characterId !== null) navigate(`/characters/${item.characterId}`)
  }

  return (
    <div className="short-page">
      {src ? (
        <AutoPlayVideo
          src={src}
          isPlaying={isActive}
          isPaused={pausedByTap || scrubbing}
          muted={isMuted}
          loop
          poster={item.thumbnailUrl}
          preload={isActive || shouldPreload ? 'auto' : 'none'}
          videoRef={video}
          onTimeUpdate={(current, duration) => setTime({ current, duration })}
        />
      ) : (
        <div
          className="short-page__fallback"
          style={{
            background: `linear-gradient(135deg, hsl(${item.hue * 360} 55% 45%), hsl(${
              (item.hue + 0.06) * 360
            } 70% 20%))`,
          }}
        />
      )}
      <div className="short-page__scrim" />

      <div className="short-page__surface" onPointerUp={onSurfaceTap}>
        {showPausedGlyph && isActive && src && (
          <Icon name="play_arrow" size={56} filled className="short-page__play" />
        )}
      </div>

      <div className="short-page__bottom">
        <button type="button" className="short-page__author" onClick={openCharacter}>
          <Avatar url={item.photoUrl} name={item.characterName} size={40} ring="white" />
          <span className="short-page__name truncate">{item.characterName}</span>
        </button>

        <div className="short-page__actions">
          <button
            type="button"
            className={`short-page__action${isLiked ? ' is-liked' : ''}`}
            aria-label={isLiked ? '좋아요 취소' : '좋아요'}
            onClick={() => {
              onLike()
              if (!isLiked) setBurst((value) => value + 1)
            }}
          >
            <Icon name="favorite" size={30} filled={isLiked} bold />
          </button>
          <button
            type="button"
            className="short-page__action"
            aria-label={isMuted ? '소리 켜기' : '소리 끄기'}
            onClick={onToggleMute}
          >
            <Icon name={isMuted ? 'volume_off' : 'volume_up'} size={22} filled bold />
          </button>
        </div>
      </div>

      {item.caption && <p className="short-page__caption truncate">{item.caption}</p>}

      {/* 하단 진행 막대 — 잡으면 멈추고, 놓은 자리로 이동해 이어 튼다 (iOS ShortsPlayerView). */}
      {isActive && src && time.duration > 0 && (
        <div className="short-page__scrub">
          <VideoScrubBar
            current={time.current}
            duration={time.duration}
            onBegin={() => setScrubbing(true)}
            onCommit={(seconds) => {
              const node = video.current
              if (node) {
                try {
                  node.currentTime = seconds
                } catch {
                  /* 메타데이터 전이면 무시 */
                }
              }
              setScrubbing(false)
            }}
          />
        </div>
      )}

      <HeartBurst trigger={burst} />
    </div>
  )
}

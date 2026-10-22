import { useEffect, useRef, useState } from 'react'
import { AutoPlayVideo } from '../../components/AutoPlayVideo'
import { Icon } from '../../components/Icon'
import { BackCircleButton } from '../../components/ScreenHeader'
import { useActiveSnapItem } from '../../hooks/useActiveSnapItem'
import { useDragScroll } from '../../hooks/useDragScroll'
import { useLocale } from '../../i18n/LocaleProvider'
import './LikedMediaViewer.css'

/**
 * 좋아요한 것만 이어서 훑는 전체화면. iOS `LikedMediaViewer` 대응.
 *
 * 숏츠와 게시물 미디어가 같은 형태로 흐르므로 화면 하나로 합쳤다 — 둘 다
 * "내가 좋아한 것"이고 훑는 방식이 다를 이유가 없다.
 */
export interface LikedMediaItem {
  id: string
  /** 목록용 축소본 */
  url: string | null
  /** 원본. 없으면 축소본을 그대로 쓴다. */
  full: string | null
  isVideo: boolean
  title: string | null
}

interface LikedMediaViewerProps {
  items: LikedMediaItem[]
  startIndex: number
  onClose: () => void
}

export function LikedMediaViewer({ items, startIndex, onClose }: LikedMediaViewerProps) {
  const { t } = useLocale()
  const scroller = useRef<HTMLDivElement | null>(null)
  const viewerDrag = useDragScroll<HTMLDivElement>('y')
  // 썸네일을 눌렀을 뿐인데 소리가 나면 안 된다. 숏츠 플레이어와 같이 음소거로 시작한다.
  const [muted, setMuted] = useState(true)
  const [pausedByTap, setPausedByTap] = useState(false)

  const { activeId, setActiveId, register } = useActiveSnapItem<string>(null, { threshold: 0.6 })

  useEffect(() => {
    const node = scroller.current
    if (!node || items.length === 0) return
    const index = Math.min(Math.max(startIndex, 0), items.length - 1)
    node.scrollTop = node.clientHeight * index
    setActiveId(items[index].id)
  }, [items, startIndex, setActiveId])

  useEffect(() => {
    setPausedByTap(false)
  }, [activeId])

  useEffect(() => {
    const onKey = (event: KeyboardEvent) => {
      if (event.key === 'Escape') onClose()
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [onClose])

  return (
    <div className="liked-viewer" data-theme="dark">
      <div className="liked-viewer__scroller" ref={scroller} {...viewerDrag}>
        {items.map((item) => {
          const src = item.full ?? item.url
          const isCurrent = item.id === activeId
          return (
            <div key={item.id} className="liked-viewer__page" ref={register(item.id)}>
              {item.isVideo && src ? (
                <AutoPlayVideo
                  src={src}
                  isPlaying={isCurrent}
                  isPaused={pausedByTap}
                  muted={muted}
                  loop
                  fit="contain"
                />
              ) : src ? (
                <img src={src} alt={item.title ?? ''} loading="lazy" />
              ) : (
                <div className="liked-viewer__blank" />
              )}

              <button
                type="button"
                className="liked-viewer__surface"
                aria-label={item.isVideo ? t('my.playPauseAria') : ''}
                onClick={() => {
                  if (item.isVideo) setPausedByTap((value) => !value)
                }}
              >
                {pausedByTap && item.isVideo && isCurrent && (
                  <Icon name="play_arrow" size={54} filled className="liked-viewer__play" />
                )}
              </button>

              {item.isVideo && (
                <button
                  type="button"
                  className="liked-viewer__mute icon-btn"
                  aria-label={t(muted ? 'common.unmute' : 'common.mute')}
                  onClick={() => setMuted((value) => !value)}
                >
                  <Icon name={muted ? 'volume_off' : 'volume_up'} size={16} filled bold />
                </button>
              )}

              {item.title && <span className="liked-viewer__title">{item.title}</span>}
            </div>
          )
        })}
      </div>

      {/* 갤러리 뷰어·숏츠 플레이어와 같은 좌상단 꺾쇠. */}
      <div className="liked-viewer__back">
        <BackCircleButton onBack={onClose} />
      </div>
    </div>
  )
}

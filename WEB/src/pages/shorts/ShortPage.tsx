import { useEffect, useRef, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { moderationApi } from '../../api/moderationApi'
import { AdultLockOverlay } from '../../components/AdultLockOverlay'
import { AutoPlayVideo } from '../../components/AutoPlayVideo'
import { PaidContentSheet } from '../../components/PaidContentSheet'
import { PaidLockOverlay } from '../../components/PaidLockOverlay'
import { Avatar } from '../../components/Avatar'
import { BlockConfirmDialog } from '../../components/BlockConfirmDialog'
import { HeartBurst } from '../../components/HeartBurst'
import { Icon } from '../../components/Icon'
import { ReportSheet } from '../../components/ReportSheet'
import { Sheet } from '../../components/Sheet'
import { VideoScrubBar } from '../../components/VideoScrubBar'
import { useAdultLock } from '../../hooks/useAdultLock'
import { useDoubleTap } from '../../hooks/useDoubleTap'
import { shortPlaybackUrl, type ShortItem } from '../../domain/shortItem'
import { useLocale } from '../../i18n/LocaleProvider'

/**
 * 숏츠 한 편(순수 표현). iOS `ShortPageView` 대응.
 *
 * `isActive` 와 `isPaused` 를 나눠 넘기는 이유는 AutoPlayVideo 주석에 있다 —
 * 화면을 벗어났다 오면 처음부터, 탭으로 멈췄다 풀면 그 자리에서.
 *
 * 사진 게시글도 쇼츠로 나온다 — 재생기에 넣으면 검은 화면만 뜨므로 그림 한 장을 그린다.
 * 세로가 아닌 영상(정사각·가로)은 꽉 채우면 얼굴까지 잘려 나가 통째로 보여 준다(`fit="adaptive"`).
 * 레일 맨 아래 ellipsis 가 신고·차단 진입점이다(App Store 1.2).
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
  /** 차단 성공 후 부모가 피드를 새로 받게 한다 — 차단한 캐릭터가 화면에서 사라진다. */
  onBlocked: () => void
  /** 유료 편을 산 뒤 — 부모가 그 편을 다시 받아 원본 주소를 채운다. */
  onPurchased: () => void
}

export function ShortPage({ item, isActive, shouldPreload, isLiked, isMuted, onLike, onToggleMute, onBlocked, onPurchased }: ShortPageProps) {
  const { t } = useLocale()
  const navigate = useNavigate()
  const [pausedByTap, setPausedByTap] = useState(false)
  const [burst, setBurst] = useState(0)
  const [scrubbing, setScrubbing] = useState(false)
  const [time, setTime] = useState({ current: 0, duration: 0 })
  /** 일시정지 글리프는 잠깐만 보인다 — 0.7초 뒤 사라진다(iOS PausedIndicator). */
  const [showPausedGlyph, setShowPausedGlyph] = useState(false)
  const [showMenu, setShowMenu] = useState(false)
  const [showReport, setShowReport] = useState(false)
  const [showBlockConfirm, setShowBlockConfirm] = useState(false)
  const [mediaReady, setMediaReady] = useState(item.isPhoto)
  const [mediaFailed, setMediaFailed] = useState(false)
  /**
   * 소재의 실제 가로세로비(가로÷세로). 넓은 화면의 미디어 상자가 이 비율을 따른다.
   * 9:16 고정이면 정사각에 가까운 소재(실제로 528×560 이 들어온다)가 위아래로 각각
   * 150px 넘는 검은 여백을 달고 나왔다. 세로 소재는 9:16 보다 더 길어지지 않게 막는다.
   */
  const [mediaRatio, setMediaRatio] = useState<number | null>(null)
  const video = useRef<HTMLVideoElement | null>(null)

  const rememberRatio = (width: number, height: number) => {
    if (!width || !height) return
    setMediaRatio(Math.max(9 / 16, width / height))
  }

  const { isAdultLocked, requestAdultVerification } = useAdultLock()
  /** 인증 전의 성인 편 — 미디어를 세우고 흐림 막으로 덮는다. 재생은 서버도 막는다. */
  const adultLocked = isAdultLocked(item.audienceRating)
  /** 아직 안 산 유료 편 — 원본 주소가 없고 썸네일은 서버가 흐린 사본을 준다. 성인 잠금이 먼저다. */
  const paidOffer = adultLocked ? null : item.paidOffer
  /** 상품 정보를 못 받은 잠긴 편도 잠금이다 — 구매 버튼만 없다. */
  const paidLocked = !adultLocked && item.paidLocked
  const locked = adultLocked || paidLocked
  const [showPurchase, setShowPurchase] = useState(false)

  const src = shortPlaybackUrl(item)
  const hasVideo = !item.isPhoto && src !== null && !locked

  useEffect(() => {
    if (!pausedByTap) {
      setShowPausedGlyph(false)
      return
    }
    setShowPausedGlyph(true)
    const id = window.setTimeout(() => setShowPausedGlyph(false), 700)
    return () => window.clearTimeout(id)
  }, [pausedByTap])

  // 화면을 벗어나면 멈춤을 푼다.
  useEffect(() => {
    if (!isActive) setPausedByTap(false)
  }, [isActive])

  const onSurfaceTap = useDoubleTap(
    () => {
      // 더블탭은 켜기만. 이미 좋아요면 연출만 튄다.
      if (!isLiked) onLike()
      setBurst((value) => value + 1)
    },
    () => {
      if (!isActive || !hasVideo) return
      setPausedByTap((value) => !value)
    },
  )

  const openCharacter = () => {
    if (item.characterId !== null) navigate(`/characters/${item.characterId}`)
  }

  const block = async () => {
    setShowBlockConfirm(false)
    if (item.characterId === null) return
    if (await moderationApi.block(item.characterId)) onBlocked()
  }

  return (
    // 영상 편이면 재생바 자리를 늘 비워 둔다.
    <div className={`short-page${hasVideo ? ' short-page--video' : ''}`}>
      <div
        className="short-page__media"
        style={mediaRatio ? ({ '--short-ratio': mediaRatio } as React.CSSProperties) : undefined}
      >
        {locked ? (
          // 잠긴 편은 영상을 아예 세우지 않는다 — 흐림 막 뒤에 썸네일 한 장만 둔다.
          item.thumbnailUrl ? (
            <img className="short-page__photo" src={item.thumbnailUrl} alt="" />
          ) : (
            <div
              className="short-page__fallback"
              style={{
                background: `linear-gradient(135deg, hsl(${item.hue * 360} 55% 45%), hsl(${(item.hue + 0.06) * 360} 70% 20%))`,
              }}
            />
          )
        ) : item.isPhoto && src ? (
          <img
            className="short-page__photo"
            src={src}
            alt=""
            onLoad={(event) =>
              rememberRatio(event.currentTarget.naturalWidth, event.currentTarget.naturalHeight)
            }
          />
        ) : src ? (
          <AutoPlayVideo
            src={src}
            isPlaying={isActive}
            isPaused={pausedByTap || scrubbing}
            muted={isMuted}
            loop
            poster={item.thumbnailUrl}
            // 비율 무관 통째로 — 세로 영상까지 꽉 채우면 잘린 부분이 노치·주소창에 걸린다(iOS e76cddd).
            fit="contain"
            preload={isActive || shouldPreload ? 'auto' : 'none'}
            videoRef={video}
            onCanPlay={() => {
              setMediaReady(true)
              const node = video.current
              if (node) rememberRatio(node.videoWidth, node.videoHeight)
            }}
            onError={() => setMediaFailed(true)}
            onTimeUpdate={(current, duration) => setTime({ current, duration })}
          />
        ) : (
          <div
            className="short-page__fallback"
            style={{
              background: `linear-gradient(135deg, hsl(${item.hue * 360} 55% 45%), hsl(${(item.hue + 0.06) * 360} 70% 20%))`,
            }}
          />
        )}
        <div className="short-page__scrim" />

        {isActive && hasVideo && !mediaReady && !mediaFailed && (
          <div className="short-page__loading" role="status" aria-label={t('shorts.loading')}>
            <div className="spinner" />
          </div>
        )}
        {isActive && mediaFailed && (
          <div className="short-page__media-error" role="alert">{t('shorts.loadFailed')}</div>
        )}

        <div className="short-page__surface" onPointerUp={onSurfaceTap}>
          {showPausedGlyph && isActive && hasVideo && <Icon name="play_arrow" size={56} filled className="short-page__play" />}
        </div>

        {/* 표면 탭(더블탭 좋아요)보다 위 — 잠긴 편의 유일한 행동은 인증이다. */}
        {adultLocked && <AdultLockOverlay onVerify={requestAdultVerification} />}
        {paidLocked && (
          <PaidLockOverlay
            price={paidOffer?.price}
            onBuy={paidOffer ? () => setShowPurchase(true) : undefined}
          />
        )}

        {/* 하단 진행 막대 — 잡으면 멈추고, 놓은 자리로 이동해 이어 튼다 (iOS ShortsPlayerView). */}
        {isActive && hasVideo && time.duration > 0 && (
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
      </div>

      <div className="short-page__bottom">
        <div className="short-page__meta">
          <button type="button" className="short-page__author" onClick={openCharacter}>
            <Avatar url={item.photoUrl} name={item.characterName} size={40} ring="white" />
            <span className="short-page__name truncate">{item.characterName}</span>
          </button>
          {item.caption && <p className="short-page__caption truncate">{item.caption}</p>}
        </div>

        <div className="short-page__actions">
          <button
            type="button"
            className={`short-page__action${isLiked ? ' is-liked' : ''}`}
            aria-label={t(isLiked ? 'common.unlike' : 'common.like')}
            onClick={() => {
              // 잠긴 편의 좋아요는 서버가 거절한다 — 인증으로 안내한다.
              if (adultLocked) {
                requestAdultVerification()
                return
              }
              onLike()
              if (!isLiked) setBurst((value) => value + 1)
            }}
          >
            <Icon name="favorite" size={30} filled={isLiked} bold />
          </button>
          <button
            type="button"
            className="short-page__action"
            aria-label={t(isMuted ? 'common.unmute' : 'common.mute')}
            onClick={onToggleMute}
          >
            <Icon name={isMuted ? 'volume_off' : 'volume_up'} size={22} filled bold />
          </button>
          {/* 신고·차단. App Store 1.2 — 부적절 콘텐츠에 대한 조치 수단. */}
          <button type="button" className="short-page__action" aria-label={t('common.more')} onClick={() => setShowMenu(true)}>
            <Icon name="more_horiz" size={22} bold />
          </button>
        </div>
      </div>

      <HeartBurst trigger={burst} />

      <Sheet open={showMenu} onClose={() => setShowMenu(false)} detent="auto" tone="dark">
        <div className="short-page__menu">
          <button
            type="button"
            className="short-page__menu-row is-destructive"
            onClick={() => {
              setShowMenu(false)
              setShowReport(true)
            }}
          >
            <Icon name="report" size={16} filled bold />
            {t('report.title')}
          </button>
          {item.characterId !== null && (
            <button
              type="button"
              className="short-page__menu-row is-destructive"
              onClick={() => {
                setShowMenu(false)
                setShowBlockConfirm(true)
              }}
            >
              <Icon name="back_hand" size={16} filled bold />{t('common.blockCharacter')}
            </button>
          )}
        </div>
      </Sheet>

      <PaidContentSheet
        open={showPurchase}
        offer={paidOffer}
        previewUrl={item.thumbnailUrl}
        characterName={item.characterName}
        characterPhotoUrl={item.photoUrl}
        isVideo={!item.isPhoto}
        onClose={() => setShowPurchase(false)}
        onPurchased={() => {
          setShowPurchase(false)
          onPurchased()
        }}
      />

      <ReportSheet open={showReport} target="shorts" targetId={item.id} onClose={() => setShowReport(false)} />
      <BlockConfirmDialog
        open={showBlockConfirm}
        characterName={item.characterName}
        onConfirm={() => void block()}
        onCancel={() => setShowBlockConfirm(false)}
      />
    </div>
  )
}

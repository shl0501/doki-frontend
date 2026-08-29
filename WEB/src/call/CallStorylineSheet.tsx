import { Icon } from '../components/Icon'
import { Sheet } from '../components/Sheet'
import { previousStageName, stageBadge, type CallStage } from '../domain/callStage'
import { callStoryline } from '../domain/callStoryline'
import './CallStorylineSheet.css'

/**
 * 단계 카드를 눌렀을 때 올라오는 이야기 시트. iOS `CallStorylineSheet` 대응.
 *
 * 카드 위쪽은 그 카드가 틀던 클립을 그대로 이어 튼다 — 누른 카드가 그대로 커진 것처럼
 * 보여야 '다른 화면으로 넘어왔다'는 끊김이 없다.
 * 통화 시작 버튼을 여기에도 두는 건, 이야기를 읽고 마음이 선 자리에서 바로 걸 수 있어야
 * 하기 때문이다.
 */
interface CallStorylineSheetProps {
  open: boolean
  stage: CallStage | null
  characterName: string
  clipUrl: string | null
  posterUrl: string | null
  onStart: () => void
  onClose: () => void
}

export function CallStorylineSheet({
  open,
  stage,
  characterName,
  clipUrl,
  posterUrl,
  onStart,
  onClose,
}: CallStorylineSheetProps) {
  if (!stage) return null

  const story = callStoryline(stage.index, characterName)
  const previous = previousStageName(stage)
  const ctaTitle = stage.isUnlocked
    ? '이 이야기로 통화하기'
    : previous
      ? `'${previous}'를 넘겨야 열려요`
      : '아직 잠긴 단계예요'

  return (
    <Sheet open={open} onClose={onClose} detent="large" tone="dark">
      <div className="storyline">
        <div className="storyline__hero">
          {clipUrl ? (
            <video src={clipUrl} autoPlay muted loop playsInline preload="auto" />
          ) : posterUrl ? (
            <img src={posterUrl} alt="" />
          ) : (
            <div className="storyline__hero-blank" />
          )}
          <div className="storyline__hero-scrim" />
          {!stage.isUnlocked && <div className="storyline__hero-lock-dim" />}

          <div className="storyline__hero-caption">
            <div className="storyline__badges">
              <span className="storyline__badge">{stageBadge(stage)}</span>
              {!stage.isUnlocked && (
                <span className="storyline__badge storyline__badge--lock">
                  <Icon name="lock" size={9} filled bold />
                  잠김
                </span>
              )}
            </div>
            <h2>{stage.name}</h2>
          </div>
        </div>

        <div className="storyline__details">
          <p className="storyline__logline">{story.logline}</p>

          <div className="storyline__chips">
            <span className="storyline__chip">
              <Icon name="location_on" size={11} filled />
              {story.place}
            </span>
            <span className="storyline__chip">
              <Icon name="schedule" size={11} />
              {story.time}
            </span>
          </div>

          <ol className="storyline__beats">
            {story.beats.map((beat, index) => (
              <li key={beat}>
                <span className="storyline__beat-num">{index + 1}</span>
                <span className="storyline__beat-text">{beat}</span>
              </li>
            ))}
          </ol>

          <div className="storyline__objective">
            <span className="storyline__objective-icon">
              <Icon name="target" size={15} filled bold />
            </span>
            <span className="storyline__objective-text">
              <small>이번 통화의 목표</small>
              <strong>{story.objective}</strong>
            </span>
          </div>
        </div>
      </div>

      <div className="storyline__cta-bar">
        <button
          type="button"
          className="storyline__cta"
          disabled={!stage.isUnlocked}
          onClick={onStart}
        >
          <Icon name={stage.isUnlocked ? 'videocam' : 'lock'} size={15} filled bold />
          {ctaTitle}
        </button>
        <button type="button" className="storyline__close" onClick={onClose}>
          다른 단계 보기
        </button>
      </div>
    </Sheet>
  )
}

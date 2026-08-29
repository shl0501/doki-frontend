import { useEffect, useRef, useState } from 'react'
import { Icon } from '../components/Icon'
import { Sheet } from '../components/Sheet'
import { MAX_TURNS } from '../config/constants'
import { previousStageName, stageBadge, type CallStage } from '../domain/callStage'
import { callStoryline } from '../domain/callStoryline'
import { withParticle } from '../domain/korean'
import './CallStorylineSheet.css'

/**
 * 단계를 고르고 통화에 들어가기 직전에 읽는 화면. iOS `CallStorylineSheet` 대응.
 *
 * 두 장이다. 앞장은 **이번 판의 규칙**, 뒷장은 **이 챕터의 이야기**다.
 * 규칙을 앞에 두는 건, 통화 안에서 처음 알게 되면 이미 늦기 때문이다 — 열 번뿐이라는
 * 것도 중간에 고백할 수 있다는 것도 다 쓰고 나서 알면 계획할 방법이 없다.
 *
 * 아래 버튼은 마지막 장에 닿기 전까지 '다음 장'이다. 잠가 두면 왜 안 눌리는지 모른 채
 * 화면을 노려보게 되므로, 잠그는 대신 다음 장으로 넘긴다.
 */
interface CallStorylineSheetProps {
  open: boolean
  stage: CallStage | null
  characterName: string
  /** 서버가 준 이 단계의 이야기. 없으면 앱 안의 기본 문구로 떨어진다. */
  serverStory?: string | null
  onStart: () => void
  onClose: () => void
}

const LAST_PAGE = 1

export function CallStorylineSheet({
  open,
  stage,
  characterName,
  serverStory,
  onStart,
  onClose,
}: CallStorylineSheetProps) {
  const [page, setPage] = useState(0)
  const pager = useRef<HTMLDivElement | null>(null)

  // 열릴 때마다 첫 장부터.
  useEffect(() => {
    if (open) setPage(0)
  }, [open])

  if (!stage) return null

  const story = callStoryline(stage.index, characterName)
  const isLastPage = page >= LAST_PAGE
  const isNextButton = stage.isPlayable && !isLastPage

  /** 서버 글은 빈 줄로 문단을 나눈 그대로 쓴다. 없으면 앱 안 문구를 이어 붙인다. */
  const paragraphs = (() => {
    const raw = serverStory?.trim()
    if (raw && raw.length > 0) {
      const split = raw
        .split('\n\n')
        .map((part) => part.trim())
        .filter((part) => part.length > 0)
      return split.length > 0 ? split : [raw]
    }
    return [story.logline, story.beats.join(' ')].filter((part) => part.length > 0)
  })()

  const ctaTitle = stage.isCleared
    ? '클리어한 이야기예요'
    : !stage.isUnlocked
      ? (() => {
          const previous = previousStageName(stage)
          return previous ? `'${previous}'를 넘겨야 열려요` : '아직 잠긴 단계예요'
        })()
      : isLastPage
        ? '도전 시작하기'
        : '어떤 이야기인지 보기'
  const ctaIcon = !stage.isPlayable ? 'lock' : isLastPage ? 'videocam' : 'chevron_right'

  const goTo = (next: number) => {
    setPage(next)
    const node = pager.current
    if (node) node.scrollTo({ left: node.clientWidth * next, behavior: 'smooth' })
  }

  return (
    <Sheet open={open} onClose={onClose} detent="large" tone="dark">
      <div className="storyline">
        {/* 어느 단계의 도전인지. 넘겨도 자리를 지킨다. */}
        <div className="storyline__header">
          <span className="storyline__badge">{stageBadge(stage)}</span>
          <h2>{stage.name}</h2>
        </div>

        <div
          className="storyline__pager"
          ref={pager}
          onScroll={(event) => {
            const node = event.currentTarget
            const next = Math.round(node.scrollLeft / Math.max(node.clientWidth, 1))
            if (next !== page) setPage(next)
          }}
        >
          {/* 앞장: 규칙 */}
          <div className="storyline__page">
            <div className="storyline__objective">
              <span className="storyline__objective-icon">
                <Icon name="target" size={15} filled bold />
              </span>
              <span className="storyline__objective-text">
                <small>이번 도전의 목표</small>
                <strong>{story.objective}</strong>
              </span>
            </div>

            <Rule
              icon="forum"
              title={`내가 말할 수 있는 건 ${MAX_TURNS}번이에요`}
              detail={`내가 보내는 말만 세요. ${withParticle(characterName, '이', '가')} 하는 대답은 횟수에 들어가지 않아요. ${MAX_TURNS}번을 다 쓰면 이번 도전은 거기서 끝나요.`}
            />
            <Rule
              icon="favorite"
              title="중간에 고백할 수 있어요"
              detail="몇 마디 나눈 뒤부터 고백할 수 있어요. 다만 고백하면 그 자리에서 판정이 나고 통화가 끝나요 — 남은 횟수는 사라져요."
            />
            <Rule
              icon="monitoring"
              title="나눈 이야기로 호감도가 매겨져요"
              detail="통화가 끝나면 친밀 · 신뢰 · 편안 · 끌림 네 가지를 매겨서 이번 사이를 넘겼는지 정해요. 넘기면 다음 이야기가 열려요."
            />
            <Rule
              icon="lightbulb"
              title="무슨 얘길 할지 모르겠다면"
              detail={`프로필에 ${withParticle(characterName, '이', '가')} 좋아하는 것과 TMI가 적혀 있어요. 아무 말이나 꺼내는 것보다 그 사람이 좋아하는 이야기를 꺼내는 쪽이 훨씬 잘 통해요.`}
            />
          </div>

          {/* 뒷장: 이야기 */}
          <div className="storyline__page">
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
            {paragraphs.map((paragraph) => (
              <p key={paragraph} className="storyline__paragraph">
                {paragraph}
              </p>
            ))}
          </div>
        </div>

        <div className="storyline__dots">
          {[0, 1].map((index) => (
            <span key={index} className={`storyline__dot${index === page ? ' is-on' : ''}`} />
          ))}
        </div>

        <div className="storyline__cta-bar">
          <button
            type="button"
            className={`storyline__cta${stage.isPlayable ? '' : ' is-locked'}`}
            disabled={!stage.isPlayable}
            onClick={() => {
              if (isLastPage) onStart()
              else goTo(page + 1)
            }}
          >
            {/* 다음 장 버튼일 때는 꺾쇠가 글 뒤에 온다 — 앞에 두면 뒤로 가는 것처럼 읽힌다. */}
            {!isNextButton && <Icon name={ctaIcon} size={15} filled bold />}
            {ctaTitle}
            {isNextButton && <Icon name={ctaIcon} size={13} bold />}
          </button>
        </div>
      </div>
    </Sheet>
  )
}

function Rule({ icon, title, detail }: { icon: string; title: string; detail: string }) {
  return (
    <div className="storyline__rule">
      <span className="storyline__rule-icon">
        <Icon name={icon} size={13} filled bold />
      </span>
      <span className="storyline__rule-text">
        <strong>{title}</strong>
        <span>{detail}</span>
      </span>
    </div>
  )
}

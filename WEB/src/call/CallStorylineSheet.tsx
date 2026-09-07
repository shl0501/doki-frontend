import { useEffect, useMemo, useRef, useState } from 'react'
import { Icon } from '../components/Icon'
import { Sheet } from '../components/Sheet'
import type { StageIntroPage as StageIntroPageModel } from '../api/types'
import { previousStageName, stageBadge, type CallStage } from '../domain/callStage'
import { turnLimit } from '../domain/callMission'
import { callStoryline } from '../domain/callStoryline'
import { withParticle } from '../domain/korean'
import { remoteConfig } from '../stores/remoteConfigStore'
import { AutoPlayVideo } from '../components/AutoPlayVideo'
import { callMediaCache } from './media/callMediaCache'
import { StageIntroPage } from './StageIntroPage'
import { TypedText } from './TypedText'
import './CallStorylineSheet.css'

/**
 * 단계를 고르고 통화에 들어가기 직전에 읽는 화면. iOS `CallStorylineSheet` 대응.
 *
 * 서버가 소개(`intro`)를 내려줬으면 **[소개 n장 + 규칙]**, 없으면 예전처럼 **[규칙 + 이야기]** 두 장이다.
 * 소개를 앞에 두는 건 이야기가 먼저 걸려야 규칙이 읽히기 때문이다. 소개 장은 영상이 화면을
 * 채우는 연출이라 머리말(단계 배지·이름)을 얹지 않고, 우상단 "건너뛰기"가 규칙 장으로 보낸다 —
 * 바로 통화로 보내지는 않는다(시작 단추는 규칙 장에 있다).
 *
 * 배경은 **영상 한 벌**이다(iOS c81d6ec). 앞 화면(단계 고르기)의 카드가 이미 같은 단계의 클립을
 * 틀고 있으므로 그것을 그대로 받아 소개 장들 뒤에 한 번만 깔고 계속 돌린다 — 장마다 다른 사진을
 * 깔면 넘길 때마다 새 파일을 받느라 검은 판이 보였다. 없으면 사진 한 장으로 고정한다. 규칙 장에서는
 * 배경을 걷고 재생도 멈춘다 — 글이 빽빽한 장이라 뒤에서 사람이 움직이면 읽기 어렵고, 안 보는
 * 영상이 회선을 쓸 이유도 없다.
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
  /** 서버가 준 넘겨 읽는 소개. 있으면 이걸로 열고, 규칙은 맨 뒤에 붙는다. */
  introPages?: StageIntroPageModel[]
  /** 소개 장 뒤에 깔 사진 — 영상이 없을 때의 폴백. */
  stagePhoto?: string | null
  /** 소개 장 뒤에 깔 영상 — 앞 화면 카드가 틀던 그 파일. */
  stageVideo?: string | null
  onStart: () => void
  onClose: () => void
}

export function CallStorylineSheet({
  open,
  stage,
  characterName,
  serverStory,
  introPages = [],
  stagePhoto = null,
  stageVideo = null,
  onStart,
  onClose,
}: CallStorylineSheetProps) {
  const [page, setPage] = useState(0)
  const pager = useRef<HTMLDivElement | null>(null)

  const intro = useMemo(() => [...introPages].sort((a, b) => a.page - b.page), [introPages])
  const hasIntro = intro.length > 0
  const lastPage = hasIntro ? intro.length : 1
  const isLastPage = page >= lastPage
  const storyPageTag = 1

  // 재생 주소는 열릴 때 한 번 고정한다. 재생 중에 원격→로컬(blob)로 갈아 끼우면 첫 프레임으로 되감긴다.
  // 픽커가 이미 받아 뒀으면 로컬이고, 아니면 원격 스트리밍으로 시작해 닫힐 때까지 그대로 둔다.
  const backdropSrc = useMemo(
    () => (open && stageVideo ? callMediaCache.playbackUrl(stageVideo) : null),
    [open, stageVideo],
  )

  // 열릴 때마다 첫 장부터.
  useEffect(() => {
    if (!open) return
    setPage(0)
    const node = pager.current
    if (node) node.scrollTo({ left: 0 })
  }, [open])

  const limit = turnLimit(remoteConfig.int)
  const story = stage ? callStoryline(stage.index, characterName) : null

  /** 서버 글은 빈 줄로 문단을 나눈 그대로 쓴다. 없으면 앱 안 문구를 이어 붙인다. */
  const paragraphs = useMemo(() => {
    const raw = serverStory?.trim()
    if (raw && raw.length > 0) {
      const split = raw
        .split('\n\n')
        .map((part) => part.trim())
        .filter((part) => part.length > 0)
      return split.length > 0 ? split : [raw]
    }
    if (!story) return []
    return [story.logline, story.beats.join(' ')].filter((part) => part.length > 0)
  }, [serverStory, story])

  if (!stage || !story) return null

  const isNextButton = stage.isPlayable && !isLastPage
  const ctaTitle = stage.isCleared
    ? '클리어한 이야기예요'
    : !stage.isUnlocked
      ? (() => {
          const previous = previousStageName(stage)
          return previous ? `'${previous}'를 넘겨야 열려요` : '아직 잠긴 단계예요'
        })()
      : hasIntro
        ? isLastPage
          ? '도전 시작하기'
          : '계속'
        : isLastPage
          ? '도전 시작하기'
          : '어떤 이야기인지 보기'
  const ctaIcon = !stage.isPlayable ? 'lock' : isLastPage ? 'videocam' : 'chevron_right'

  const goTo = (next: number) => {
    setPage(next)
    const node = pager.current
    if (node) node.scrollTo({ left: node.clientWidth * next, behavior: 'smooth' })
  }

  const rulesPage = (
    <div className="storyline__page storyline__page--rules">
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
        title={`내가 말할 수 있는 건 ${limit}번이에요`}
        detail={`내가 보내는 말만 세요. ${withParticle(characterName, '이', '가')} 하는 대답은 횟수에 들어가지 않아요. ${limit}번을 다 쓰면 이번 도전은 거기서 끝나요.`}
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
  )

  // 이야기도 한 글자씩 떨어진다. 문단은 앞 문단이 다 떨어진 뒤에 시작한다.
  const storyPage = (
    <div className="storyline__page storyline__page--story">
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
      {paragraphs.map((paragraph, idx) => {
        const prefix = paragraphs.slice(0, idx).reduce((sum, p) => sum + Array.from(p).length, 0)
        return (
          <TypedText
            key={paragraph}
            className="storyline__paragraph"
            text={paragraph}
            perCharacter={0.018}
            startDelay={0.15 + prefix * 0.018 + idx * 0.35}
            isActive={page === storyPageTag}
          />
        )
      })}
    </div>
  )

  const pageCount = hasIntro ? intro.length + 1 : 2

  return (
    <Sheet open={open} onClose={onClose} detent="large" tone="dark">
      <div className={`storyline${hasIntro ? ' storyline--intro' : ''}`}>
        {/* 소개 장은 사진이 화면을 채우는 연출이라 머리말을 얹지 않는다. */}
        {(!hasIntro || isLastPage) && (
          <div className="storyline__header">
            <span className="storyline__badge">{stageBadge(stage)}</span>
            <h2>{stage.name}</h2>
          </div>
        )}

        <div className="storyline__pager-wrap">
          {/* 소개 장들 뒤에 한 벌만. 규칙 장에서는 걷고 멈춘다(isPaused — 돌아오면 그 자리에서 이어진다). */}
          {hasIntro && (
            <div className={`storyline__backdrop${isLastPage ? ' is-hidden' : ''}`} aria-hidden="true">
              {backdropSrc ? (
                <AutoPlayVideo src={backdropSrc} isPlaying isPaused={isLastPage} muted loop fit="cover" preload="auto" />
              ) : stagePhoto ? (
                <img src={stagePhoto} alt="" />
              ) : (
                <div className="storyline__backdrop-blank" />
              )}
              <div className="storyline__backdrop-scrim" />
            </div>
          )}
          <div
            className="storyline__pager"
            ref={pager}
            onScroll={(event) => {
              const node = event.currentTarget
              const next = Math.round(node.scrollLeft / Math.max(node.clientWidth, 1))
              if (next !== page) setPage(next)
            }}
          >
            {hasIntro ? (
              <>
                {intro.map((item, idx) => (
                  <div key={item.page} className="storyline__page storyline__page--intro">
                    {/* 보이는 장에서만 타이핑이 시작된다 — 미리 만들어진 옆 장에서 연출이 먼저 돌지 않게. */}
                    <StageIntroPage page={item} isActive={open && page === idx} />
                  </div>
                ))}
                {rulesPage}
              </>
            ) : (
              <>
                {rulesPage}
                {storyPage}
              </>
            )}
          </div>

          {/* 소개를 건너뛰고 규칙 장으로 간다. 바로 통화로 보내지는 않는다. */}
          {hasIntro && !isLastPage && (
            <button type="button" className="storyline__skip" onClick={() => goTo(lastPage)}>
              건너뛰기
              <Icon name="fast_forward" size={9} filled bold />
            </button>
          )}
        </div>

        <div className="storyline__dots">
          {Array.from({ length: pageCount }, (_, index) => (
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

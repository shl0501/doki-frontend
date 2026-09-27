import { useEffect, useId, useLayoutEffect, useMemo, useRef, useState } from 'react'
import { createPortal } from 'react-dom'
import { Icon } from '../components/Icon'
import type { StageIntroPage as StageIntroPageModel, StageIntroPanel as StageIntroPanelModel } from '../api/types'
import { previousStageName, stageBadge, type CallStage } from '../domain/callStage'
import { turnLimit } from '../domain/callMission'
import { callStoryline } from '../domain/callStoryline'
import { withParticle } from '../domain/korean'
import { remoteConfig } from '../stores/remoteConfigStore'
import { AutoPlayVideo } from '../components/AutoPlayVideo'
import { callMediaCache } from './media/callMediaCache'
import { StageIntroPage } from './StageIntroPage'
import { StageIntroPanels } from './StageIntroPanels'
import { TypedText } from './TypedText'
import { useDragScroll } from '../hooks/useDragScroll'
import { useLocale } from '../i18n/LocaleProvider'
import './CallStorylineSheet.css'

/**
 * 단계를 고르고 통화에 들어가기 직전에 읽는 화면. iOS `CallStorylineSheet` 대응.
 *
 * 서버가 소개(`intro`)를 내려줬으면 **[소개 n장 + 규칙]**, 없으면 예전처럼 **[규칙 + 이야기]** 두 장이다.
 * 웹에서는 캐릭터 영상과 읽는 영역을 나란히 배치하고, 좁은 창에서는 사진을 위로 옮긴다.
 * 상단의 스킵은 앱과 같이 바로 통화를 시작하며, 잠긴 단계에서는 비활성화한다.
 *
 * 배경은 **영상 한 벌**이다(iOS c81d6ec). 앞 화면(단계 고르기)의 카드가 이미 같은 단계의 클립을
 * 틀고 있으므로 그것을 그대로 받아 시각 영역에서 한 번만 재생한다. 영상이 없거나 로딩 중이면
 * 사진을 보여준다. 규칙 장에서는 읽기에 집중할 수 있게 재생을 멈춘다.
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
  /** 웹툰 인트로(독백+사진). 있으면 `introPages` 대신 이걸 그린다 — 서버가 채우는 순간 전환된다. */
  introPanels?: StageIntroPanelModel[]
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
  introPanels = [],
  stagePhoto = null,
  stageVideo = null,
  onStart,
  onClose,
}: CallStorylineSheetProps) {
  const { locale, t } = useLocale()
  const [page, setPage] = useState(0)
  const dialog = useRef<HTMLDialogElement>(null)
  const closeButton = useRef<HTMLButtonElement>(null)
  const backdropPressed = useRef(false)
  const titleId = useId()
  const pager = useRef<HTMLDivElement | null>(null)
  const pagerDrag = useDragScroll<HTMLDivElement>('x')

  const intro = useMemo(() => [...introPages].sort((a, b) => a.page - b.page), [introPages])
  // 웹툰 인트로 — 있으면 넘김 장 대신 이걸 그린다. 시작 버튼은 끝까지 읽어야 열린다.
  const panels = useMemo(() => [...introPanels].sort((a, b) => a.no - b.no), [introPanels])
  const hasPanels = panels.length > 0
  const [panelsDone, setPanelsDone] = useState(false)
  const revealNext = useRef<(() => void) | null>(null)
  useEffect(() => { if (open) setPanelsDone(false) }, [open])
  const hasIntro = !hasPanels && intro.length > 0
  const lastPage = hasIntro ? intro.length : 1
  const isLastPage = hasPanels ? panelsDone : page >= lastPage
  const showingRules = hasPanels ? false : hasIntro ? isLastPage : page === 0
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

  useEffect(() => {
    if (!open) return
    const node = dialog.current
    if (!node) return
    const trigger = document.activeElement
    node.showModal()
    closeButton.current?.focus({ preventScroll: true })
    return () => {
      node.close()
      if (trigger instanceof HTMLElement && trigger.isConnected) trigger.focus({ preventScroll: true })
    }
  }, [open])

  // 창을 줄여도 지금 읽던 장을 유지한다. 첫 관찰은 진행 중인 smooth 이동을 건드리지 않는다.
  const currentPage = useRef(page)
  useLayoutEffect(() => { currentPage.current = page }, [page])
  useEffect(() => {
    const node = pager.current
    if (!open || !node) return
    let width = node.clientWidth
    const observer = new ResizeObserver(() => {
      if (node.clientWidth === width) return
      width = node.clientWidth
      node.scrollTo({ left: width * currentPage.current, behavior: 'instant' })
    })
    observer.observe(node)
    return () => observer.disconnect()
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

  if (!open || !stage || !story) return null

  const isNextButton = stage.isPlayable && !isLastPage
  const ctaTitle = stage.isCleared
    ? t('클리어한 이야기예요')
    : !stage.isUnlocked
      ? (() => {
          const previous = previousStageName(stage)
          return previous
            ? locale === 'ko-KR'
              ? `${withParticle(previous, '을', '를')} 넘겨야 열려요`
              : locale === 'ja-JP'
                ? `${t(previous)}をクリアすると解放されます`
                : `Complete ${t(previous)} to unlock`
            : t('아직 잠긴 단계예요')
        })()
      : hasIntro || hasPanels
        ? isLastPage
          ? t('도전 시작하기')
          : t('계속')
        : isLastPage
          ? t('도전 시작하기')
          : t('어떤 이야기인지 보기')
  const ctaIcon = !stage.isPlayable ? 'lock' : isLastPage ? 'videocam' : 'chevron_right'

  const goTo = (next: number) => {
    const target = Math.max(0, Math.min(lastPage, next))
    setPage(target)
    const node = pager.current
    if (node) node.scrollTo({ left: node.clientWidth * target, behavior: 'smooth' })
  }

  const rulesPage = (
    <div className="storyline__page storyline__page--rules">
      <div className="storyline__objective">
        <span className="storyline__objective-icon">
          <Icon name="target" size={15} filled bold />
        </span>
        <span className="storyline__objective-text">
          <small>{t('이번 도전의 목표')}</small>
          <strong>{story.objective}</strong>
        </span>
      </div>

      <Rule
        icon="forum"
        title={locale === 'ko-KR' ? `내가 말할 수 있는 건 ${limit}번이에요` : locale === 'ja-JP' ? `話せるのは${limit}回です` : `You can speak ${limit} times`}
        detail={locale === 'ko-KR' ? `내가 보내는 말만 세요. ${withParticle(characterName, '이', '가')} 하는 대답은 횟수에 들어가지 않아요. ${limit}번을 다 쓰면 이번 도전은 거기서 끝나요.` : locale === 'ja-JP' ? `あなたの発言だけを数えます。${characterName}の返事は回数に含まれません。${limit}回すべて使うと、この挑戦は終了します。` : `Only your messages count. ${characterName}'s replies do not use a turn. The challenge ends after you use all ${limit} turns.`}
      />
      <Rule
        icon="favorite"
        title={t('중간에 고백할 수 있어요')}
        detail={t('몇 마디 나눈 뒤부터 고백할 수 있어요. 다만 고백하면 그 자리에서 판정이 나고 통화가 끝나요 — 남은 횟수는 사라져요.')}
      />
      <Rule
        icon="monitoring"
        title={t('나눈 이야기로 호감도가 매겨져요')}
        detail={t('통화가 끝나면 친밀 · 신뢰 · 편안 · 끌림 네 가지를 매겨서 이번 사이를 넘겼는지 정해요. 넘기면 다음 이야기가 열려요.')}
      />
      <Rule
        icon="lightbulb"
        title={t('무슨 얘길 할지 모르겠다면')}
        detail={locale === 'ko-KR' ? `프로필에 ${withParticle(characterName, '이', '가')} 좋아하는 것과 TMI가 적혀 있어요. 아무 말이나 꺼내는 것보다 그 사람이 좋아하는 이야기를 꺼내는 쪽이 훨씬 잘 통해요.` : locale === 'ja-JP' ? `プロフィールには${characterName}の好きなものや豆知識があります。相手が好きな話題を選ぶと、会話がもっと自然に続きます。` : `The profile includes ${characterName}'s interests and fun facts. Talking about something they like works much better than choosing a random topic.`}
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

  return createPortal(
    <dialog
      ref={dialog}
      className={`storyline-dialog${hasPanels ? ' storyline-dialog--panels' : ''}`}
      aria-labelledby={titleId}
      onCancel={(event) => { event.preventDefault(); onClose() }}
      onPointerDown={(event) => { backdropPressed.current = event.target === event.currentTarget }}
      onClick={(event) => {
        if (backdropPressed.current && event.target === event.currentTarget) onClose()
        backdropPressed.current = false
      }}
    >
      <nav className="storyline__navigation" aria-label={t('이야기')}>
        <button ref={closeButton} type="button" aria-label={t('뒤로가기')} onClick={onClose}><Icon name="chevron_left" size={24} /></button>
        <button type="button" disabled={!stage.isPlayable} onClick={onStart}>{t('스킵하고 바로 시작')}<Icon name="arrow_forward" size={16} /></button>
      </nav>
      <div className={`storyline${hasIntro || hasPanels ? ' storyline--intro' : ''}${hasPanels ? ' storyline--panels' : ''}`}>
        {/* 웹툰 인트로는 영상+텍스트 화면을 통째로 대체한다 — 영상은 아예 틀지 않는다.
            사진은 대본의 패널이 들고 온다. */}
        {!hasPanels && (
        <aside className="storyline__visual">
          {stagePhoto && <img src={stagePhoto} alt="" />}
          {backdropSrc && (
            <StorylineVideo key={backdropSrc} src={backdropSrc} paused={showingRules} poster={stagePhoto} />
          )}
          <div className="storyline__visual-shade" />
          <div className="storyline__visual-caption">
            <span>CHAPTER {String(stage.index).padStart(2, '0')}</span>
            <strong>{characterName}</strong>
            <p>{stage.name}</p>
          </div>
        </aside>
        )}

        <div className="storyline__content">
          <header className="storyline__header">
            <div>
              <p className="storyline__badge">{t(stageBadge(stage))}</p>
              <h2 id={titleId}>{t(showingRules ? '도전 안내' : '이야기의 시작')}</h2>
            </div>

          </header>

          {!hasPanels && (
          <div className="storyline__reading-head">
            <span>{page + 1} / {pageCount}</span>
            {hasIntro && !isLastPage && (
              <button type="button" className="storyline__skip" onClick={() => goTo(lastPage)}>
                {t('건너뛰기')} <Icon name="arrow_forward" size={16} />
              </button>
            )}
          </div>
          )}

        {hasPanels ? (
        <div className="storyline__pager-wrap">
          {/* 웹툰 인트로 — 내리는 동작마다 패널이 "툭" 나타난다. 시작 버튼은 다 읽어야 열린다. */}
          <StageIntroPanels panels={panels} onProgress={setPanelsDone} revealRef={revealNext} />
        </div>
        ) : (
        <div className="storyline__pager-wrap">
          <div
            className="storyline__pager"
            ref={pager}
            {...pagerDrag}
            onScroll={(event) => {
              const node = event.currentTarget
              const next = Math.max(0, Math.min(lastPage, Math.round(node.scrollLeft / Math.max(node.clientWidth, 1))))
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

        </div>
        )}

        {!hasPanels && (
        <div className="storyline__dots">
          {Array.from({ length: pageCount }, (_, index) => (
            <button
              key={index}
              type="button"
              className={`storyline__dot${index === page ? ' is-on' : ''}`}
              aria-label={locale === 'ko-KR' ? `${index + 1}페이지로` : locale === 'ja-JP' ? `${index + 1}ページへ` : `Go to page ${index + 1}`}
              aria-current={index === page ? 'step' : undefined}
              onClick={() => goTo(index)}
            />
          ))}
        </div>
        )}

        <div className="storyline__cta-bar">
          <button type="button" className="storyline__previous" aria-label={t('이전 페이지')} disabled={hasPanels || page === 0} onClick={() => goTo(page - 1)}>
            <Icon name="chevron_left" size={22} />
          </button>
          <button
            type="button"
            className={`storyline__cta${stage.isPlayable ? '' : ' is-locked'}`}
            disabled={!stage.isPlayable}
            onClick={() => {
              if (isLastPage) onStart()
              else if (hasPanels) revealNext.current?.()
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
      </div>
    </dialog>,
    document.body,
  )
}

/** 첫 영상 프레임이 준비될 때까지 아래 사진을 유지해 검은 로딩 화면을 막는다. */
function StorylineVideo({ src, paused, poster }: { src: string; paused: boolean; poster: string | null }) {
  const videoRef = useRef<HTMLVideoElement>(null)
  const [ready, setReady] = useState(false)
  useEffect(() => {
    const video = videoRef.current
    if (!video) return
    const show = () => setReady(true)
    const hide = () => setReady(false)
    const frame = typeof video.requestVideoFrameCallback === 'function'
      ? video.requestVideoFrameCallback(show)
      : undefined
    if (frame === undefined) video.addEventListener('loadeddata', show)
    video.addEventListener('error', hide)
    return () => {
      if (frame !== undefined) video.cancelVideoFrameCallback(frame)
      video.removeEventListener('loadeddata', show)
      video.removeEventListener('error', hide)
    }
  }, [])
  return <AutoPlayVideo src={src} videoRef={videoRef} isPlaying isPaused={paused} muted loop fit="cover" preload="auto" poster={poster} style={{ opacity: ready ? 1 : 0 }} />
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

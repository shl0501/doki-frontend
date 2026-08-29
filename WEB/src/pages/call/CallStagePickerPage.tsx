import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { useNavigate, useParams } from 'react-router-dom'
import { Icon } from '../../components/Icon'
import { CallStorylineSheet } from '../../call/CallStorylineSheet'
import { callMediaCache } from '../../call/media/callMediaCache'
import { ensureAudioContext } from '../../call/rtc/audioContext'
import { characterApi } from '../../api/characterApi'
import { allCallStages, previousStageName, stageBadge, type CallStage } from '../../domain/callStage'
import { callStoryline } from '../../domain/callStoryline'
import { GIRLFRIEND_STAGE } from '../../config/constants'
import { useStageStore } from '../../stores/stageStore'
import './CallStagePickerPage.css'

/**
 * '어느 단계의 그녀를 만날지' 고르는 화면. iOS `CallStagePickerView` 대응.
 *
 * 단계마다 의상·장소가 통째로 다른 클립 세트가 한 벌씩 있다(ADR-0015). 그래서 고르는
 * 행위 자체가 미리보기여야 한다 — 목록을 훑고 따로 '클립 보기'를 누르는 대신,
 * **가운데 온 카드가 그 단계의 클립을 바로 튼다.**
 *
 * 양옆으로 이웃 단계를 걸쳐 두는 건 잠긴 단계를 감추지 않기 위해서다.
 *
 * ### AudioContext 는 여기서 만든다
 * 통화 시작 버튼이 이 앱에서 통화 흐름의 **첫 사용자 제스처**다. 여기서 만들지 않으면
 * 통화 화면의 AudioContext 가 `suspended` 로 태어나 WebRTC 소리가 아예 안 난다.
 */
export default function CallStagePickerPage() {
  const { characterId = '' } = useParams()
  const navigate = useNavigate()
  const numericId = Number.parseInt(characterId, 10)

  const reachedStage = useStageStore((state) => {
    const value = state.stages[characterId]
    return value !== undefined && value > 0 ? value : null
  })
  const isGirlfriend = reachedStage === GIRLFRIEND_STAGE

  const stages = useMemo(() => allCallStages(reachedStage), [reachedStage])

  const [name, setName] = useState('')
  const [posterUrl, setPosterUrl] = useState<string | null>(null)
  const [clipUrls, setClipUrls] = useState<Record<number, string>>({})
  const [cacheGeneration, setCacheGeneration] = useState(0)
  const [storyStage, setStoryStage] = useState<CallStage | null>(null)

  // 지금 올라와 있는 단계에서 시작한다. 매번 1단계부터 넘겨 오게 하면 번거롭다.
  const initialCenter = useMemo(() => {
    const unlocked = [...stages].reverse().find((stage) => stage.isUnlocked)
    return (unlocked ?? stages[0])?.index ?? 1
  }, [stages])
  const [centeredIndex, setCenteredIndex] = useState(initialCenter)

  const track = useRef<HTMLDivElement | null>(null)
  const didCenter = useRef(false)

  /* ------------------------------ 로드 ------------------------------ */

  useEffect(() => {
    if (!Number.isFinite(numericId)) return
    const controller = new AbortController()
    void characterApi
      .profile(numericId, controller.signal)
      .then((detail) => {
        setName(detail.name ?? '')
        setPosterUrl(detail.profile_photo_url)

        /*
         * 카드가 트는 건 통화 클립이 아니라 그 단계의 미리보기 영상(`stage_preview`)이다.
         * 그 단계 영상이 없으면 비워 둔다 — 다른 단계 영상을 이 단계인 척 틀지 않는다.
         * 1단계만 예외로 프로필 영상을 쓴다(둘은 원래 같은 자산이다).
         */
        const previews = detail.stage_preview_urls ?? {}
        const urls: Record<number, string> = {}
        for (const stage of stages) {
          const raw = previews[String(stage.index)]
          if (raw) urls[stage.index] = raw
          else if (stage.index === 1 && detail.profile_video_url) {
            urls[stage.index] = detail.profile_video_url
          }
        }
        setClipUrls(urls)
        callMediaCache.prefetch(Object.values(urls))
      })
      .catch(() => {
        /* 포스터 없이 시작한다 */
      })
    return () => controller.abort()
  }, [numericId, stages])

  useEffect(() => callMediaCache.onChange(() => setCacheGeneration((v) => v + 1)), [])

  /* ------------------------- 가로 캐러셀 중심 ------------------------- */

  useEffect(() => {
    const node = track.current
    if (!node || didCenter.current) return
    const card = node.querySelector<HTMLElement>(`[data-stage="${initialCenter}"]`)
    if (!card) return
    didCenter.current = true
    // scrollIntoView 는 세로 스크롤까지 건드린다. 가로 위치만 직접 계산한다.
    node.scrollLeft = card.offsetLeft - (node.clientWidth - card.clientWidth) / 2
    setCenteredIndex(initialCenter)
  }, [initialCenter, clipUrls])

  /** 가운데에 가장 가까운 카드를 찾는다(IntersectionObserver 대신 — 카드가 3개뿐이다). */
  const onScroll = useCallback(() => {
    const node = track.current
    if (!node) return
    const center = node.scrollLeft + node.clientWidth / 2
    let best: { index: number; distance: number } | null = null
    for (const card of node.querySelectorAll<HTMLElement>('[data-stage]')) {
      const cardCenter = card.offsetLeft + card.clientWidth / 2
      const distance = Math.abs(cardCenter - center)
      const index = Number.parseInt(card.dataset.stage ?? '0', 10)
      if (!best || distance < best.distance) best = { index, distance }
    }
    if (best && best.index !== centeredIndex) setCenteredIndex(best.index)
  }, [centeredIndex])

  const scrollToStage = (index: number) => {
    const node = track.current
    const card = node?.querySelector<HTMLElement>(`[data-stage="${index}"]`)
    if (!node || !card) return
    node.scrollTo({
      left: card.offsetLeft - (node.clientWidth - card.clientWidth) / 2,
      behavior: 'smooth',
    })
  }

  /* ------------------------------ 시작 ------------------------------ */

  const start = useCallback(
    (stage: CallStage) => {
      if (!stage.isUnlocked) return
      // 통화 흐름의 첫 사용자 제스처. 여기서 만들어야 소리가 난다.
      ensureAudioContext()
      setStoryStage(null)
      navigate(`/call/${characterId}/connecting?stage=${stage.index}`)
    },
    [characterId, navigate],
  )

  const selected = stages.find((stage) => stage.index === centeredIndex) ?? null
  const ctaTitle = !selected
    ? '통화하기'
    : selected.isUnlocked
      ? isGirlfriend
        ? '여기서 만나기'
        : '이 단계에서 통화하기'
      : (() => {
          const previous = previousStageName(selected)
          return previous ? `'${previous}'를 넘겨야 열려요` : '아직 잠긴 단계예요'
        })()

  return (
    <div className="stage-picker">
      <header className="stage-picker__header">
        <div className="stage-picker__title-row">
          <button type="button" className="stage-picker__back" aria-label="뒤로" onClick={() => navigate(-1)}>
            <Icon name="chevron_left" size={22} bold />
          </button>
          <h1>{isGirlfriend ? '오늘은 어디서 만날까요?' : '어느 단계에서 만날까요?'}</h1>
        </div>
        <p className="stage-picker__subtitle">
          {isGirlfriend
            ? `만나는 곳마다 ${name}의 모습이 달라요`
            : `단계마다 ${name}의 모습도 만나는 곳도 달라요`}
        </p>
      </header>

      {/*
        `cacheGeneration` 을 data 속성으로 읽어 캐시가 채워질 때 이 서브트리를 다시 그린다.
        callMediaCache.playbackUrl 은 동기 조회라 상태로 물지 않으면 갱신 신호가 없다.
      */}
      <div
        className="stage-picker__track"
        ref={track}
        onScroll={onScroll}
        data-cache-generation={cacheGeneration}
      >
        {stages.map((stage) => {
          const isCentered = stage.index === centeredIndex
          const remote = clipUrls[stage.index]
          const src = remote ? callMediaCache.playbackUrl(remote) : null
          const caption = stage.isUnlocked
            ? isGirlfriend
              ? `${name}와 추억이 있는 곳이에요`
              : `지금 ${name}를 만날 수 있어요`
            : (() => {
                const previous = previousStageName(stage)
                return previous ? `'${previous}' 단계를 넘기면 열려요` : '아직 잠긴 단계예요'
              })()

          return (
            <button
              key={stage.index}
              type="button"
              data-stage={stage.index}
              className={`stage-card${isCentered ? ' is-centered' : ''}${
                stage.isUnlocked ? '' : ' is-locked'
              }`}
              onClick={() => {
                // 옆 카드를 눌렀을 땐 이야기부터 펼치지 않는다. 걸쳐 보이던 걸 끌어오는 게 먼저다.
                if (isCentered) setStoryStage(stage)
                else scrollToStage(stage.index)
              }}
            >
              {/* 가운데 카드만 재생한다. 옆 카드는 첫 프레임만 물고 멈춰 있다. */}
              {src ? (
                <video
                  className="stage-card__media"
                  src={src}
                  muted
                  loop
                  playsInline
                  preload="metadata"
                  autoPlay={isCentered}
                  ref={(node) => {
                    if (!node) return
                    if (isCentered) void node.play().catch(() => {})
                    else node.pause()
                  }}
                />
              ) : posterUrl ? (
                // 세트가 아직 없는 단계. 다른 단계 영상을 이 단계인 척 틀지 않고 사진으로 둔다.
                <img className="stage-card__media" src={posterUrl} alt="" />
              ) : (
                <div className="stage-card__media stage-card__media--blank" />
              )}

              <div className="stage-card__scrim" />
              {!stage.isUnlocked && <div className="stage-card__lock-dim" />}

              <div className="stage-card__top">
                {!isGirlfriend && <span className="stage-card__badge">{stageBadge(stage)}</span>}
                <div className="spacer" />
                {!stage.isUnlocked && (
                  <span className="stage-card__lock">
                    <Icon name="lock" size={12} filled bold />
                  </span>
                )}
              </div>

              <div className="stage-card__bottom">
                <h2>
                  {isGirlfriend ? callStoryline(stage.index, name).place : stage.name}
                </h2>
                <p>{caption}</p>
                {isCentered && (
                  <span className="stage-card__story-hint">
                    <Icon name="menu_book" size={10} filled bold />
                    어떤 이야기인지 보기
                  </span>
                )}
              </div>
            </button>
          )
        })}
      </div>

      <div className="stage-picker__dots">
        {stages.map((stage) => (
          <span
            key={stage.index}
            className={`stage-picker__dot${stage.index === centeredIndex ? ' is-on' : ''}${
              stage.isUnlocked ? '' : ' is-locked'
            }`}
          />
        ))}
      </div>

      <div className="stage-picker__cta-bar">
        <button
          type="button"
          className="cta-call"
          disabled={!selected?.isUnlocked}
          onClick={() => selected && start(selected)}
        >
          <Icon name={selected?.isUnlocked ? 'videocam' : 'lock'} size={15} filled bold />
          {ctaTitle}
        </button>
      </div>

      <CallStorylineSheet
        open={storyStage !== null}
        stage={storyStage}
        characterName={name}
        clipUrl={
          storyStage && clipUrls[storyStage.index]
            ? callMediaCache.playbackUrl(clipUrls[storyStage.index])
            : null
        }
        posterUrl={posterUrl}
        onStart={() => storyStage && start(storyStage)}
        onClose={() => setStoryStage(null)}
      />
    </div>
  )
}

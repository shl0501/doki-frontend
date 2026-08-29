import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { useNavigate, useParams } from 'react-router-dom'
import { Icon } from '../../components/Icon'
import { CallStorylineSheet } from '../../call/CallStorylineSheet'
import { callMediaCache } from '../../call/media/callMediaCache'
import { ensureAudioContext } from '../../call/rtc/audioContext'
import { characterApi } from '../../api/characterApi'
import {
  allCallStages,
  previousStageName,
  stageBadge,
  startStage,
  type CallStage,
} from '../../domain/callStage'
import { callStoryline } from '../../domain/callStoryline'
import { GIRLFRIEND_STAGE } from '../../config/constants'
import { useStageStore } from '../../stores/stageStore'
import './CallStagePickerPage.css'

/**
 * '어느 단계의 그녀를 만날지' 고르는 화면. iOS `CallStagePickerView` 대응.
 *
 * 단계마다 의상·장소가 통째로 다른 클립 세트가 한 벌씩 있다(ADR-0015). 그래서 고르는
 * 행위 자체가 미리보기여야 한다 — 가운데 온 카드가 그 단계의 미리보기 영상을 튼다.
 * 양옆으로 이웃 단계를 걸쳐 두는 건 잠긴 단계를 감추지 않기 위해서다.
 *
 * **영상은 지금 도전하는 단계 하나만 받는다.** 카드가 셋인데 셋 다 영상이면 화면을
 * 열자마자 20MB 를 먹는다. 옆 카드는 사진(서버 `stages[].photo_url`)이면 충분하다.
 *
 * iOS 처럼 헤더는 뒤로가기만 남긴다 — 카드가 이미 단계 이름으로 무엇을 고르는지
 * 말하고 있어서, 제목을 또 달면 카드가 그만큼 밀려 내려간다.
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
  /** 도전 단계의 미리보기 영상. 다른 단계는 사진으로 둔다. */
  const [clipUrls, setClipUrls] = useState<Record<number, string>>({})
  /** 단계별 사진(서버 stages[].photo_url). 도전 단계를 뺀 나머지 카드가 쓴다. */
  const [photoUrls, setPhotoUrls] = useState<Record<number, string>>({})
  /** 서버가 쓴 단계별 이야기. 시트의 뒷장이 읽는다. */
  const [stageStories, setStageStories] = useState<Record<number, string>>({})
  const [cacheGeneration, setCacheGeneration] = useState(0)
  const [storyStage, setStoryStage] = useState<CallStage | null>(null)

  // 지금 도전할 수 있는 자리에서 시작한다(iOS startStage).
  const initialCenter = useMemo(() => startStage(stages)?.index ?? 1, [stages])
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

        const options = detail.stages ?? []
        const stories: Record<number, string> = {}
        const photos: Record<number, string> = {}
        for (const option of options) {
          if (option.story) stories[option.index] = option.story
          if (option.photo_url) photos[option.index] = option.photo_url
        }
        setStageStories(stories)
        setPhotoUrls(photos)

        // 영상은 도전 단계 하나만. 그 단계 미리보기가 없으면 1단계에 한해 프로필
        // 영상으로 대신한다 — 둘은 원래 같은 자산이라 다른 단계인 척하는 일이 없다.
        const serverStage = detail.stage ?? 0
        const challenge = startStage(allCallStages(serverStage > 0 ? serverStage : reachedStage))
        const urls: Record<number, string> = {}
        if (challenge) {
          const raw = detail.stage_preview_urls?.[String(challenge.index)]
          if (raw) urls[challenge.index] = raw
          else if (challenge.index === 1 && detail.profile_video_url) {
            urls[challenge.index] = detail.profile_video_url
          }
        }
        setClipUrls(urls)
        callMediaCache.prefetch(Object.values(urls))
      })
      .catch(() => {
        /* 포스터 없이 시작한다 */
      })
    return () => controller.abort()
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [numericId])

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
      if (!stage.isPlayable) return
      // 통화 흐름의 첫 사용자 제스처. 여기서 만들어야 소리가 난다.
      ensureAudioContext()
      setStoryStage(null)
      navigate(`/call/${characterId}/connecting?stage=${stage.index}`)
    },
    [characterId, navigate],
  )

  const selected = stages.find((stage) => stage.index === centeredIndex) ?? null
  const playable = selected?.isPlayable ?? false

  /** 깬 단계는 다시 고를 수 없다. 왜 못 누르는지를 버튼이 직접 말한다. */
  const ctaTitle = !selected
    ? '통화하기'
    : selected.isCleared
      ? '클리어한 이야기예요'
      : !selected.isUnlocked
        ? (() => {
            const previous = previousStageName(selected)
            return previous ? `'${previous}'를 넘겨야 열려요` : '아직 잠긴 단계예요'
          })()
        : isGirlfriend
          ? '여기서 만나기'
          : '스테이지 도전하기'
  const ctaIcon = !selected
    ? 'videocam'
    : selected.isCleared
      ? 'check_circle'
      : selected.isUnlocked
        ? 'videocam'
        : 'lock'

  return (
    <div className="stage-picker">
      {/* 위쪽은 뒤로가기만 남긴다 — 카드가 이미 무엇을 고르는지 말하고 있다. */}
      <header className="stage-picker__header">
        <button type="button" className="stage-picker__back" aria-label="뒤로" onClick={() => navigate(-1)}>
          <Icon name="chevron_left" size={22} bold />
        </button>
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
          const photo = photoUrls[stage.index] ?? posterUrl

          return (
            <button
              key={stage.index}
              type="button"
              data-stage={stage.index}
              className={`stage-card${isCentered ? ' is-centered' : ''}${
                stage.isPlayable ? ' is-playable' : ''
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
              ) : photo ? (
                // 도전하지 않는 단계는 사진이다. 그 단계 사진이 없으면 프로필 사진으로 떨어진다.
                <img className="stage-card__media" src={photo} alt="" />
              ) : (
                <div className="stage-card__media stage-card__media--blank" />
              )}

              <div className="stage-card__scrim" />
              {/* 잠긴 단계도 깬 단계도 미리보기는 보인다. 살짝만 눕힌다. */}
              {!stage.isPlayable && <div className="stage-card__lock-dim" />}

              {/* 못 고르는 카드는 한가운데에 이유를 찍는다 (iOS StageStamp). */}
              {stage.isCleared ? (
                <div className="stage-card__stamp">
                  <span className="stage-card__stamp-icon is-cleared">
                    <Icon name="check" size={24} bold />
                  </span>
                  <strong>클리어</strong>
                  <p>이미 넘긴 이야기예요</p>
                </div>
              ) : !stage.isUnlocked ? (
                <div className="stage-card__stamp">
                  <span className="stage-card__stamp-icon">
                    <Icon name="lock" size={24} filled bold />
                  </span>
                  <strong>잠김</strong>
                  <p>
                    {(() => {
                      const previous = previousStageName(stage)
                      return previous
                        ? `'${previous}'를 먼저 넘겨야 열려요`
                        : '아직 열리지 않은 이야기예요'
                    })()}
                  </p>
                </div>
              ) : null}

              <div className="stage-card__top">
                {!isGirlfriend && <span className="stage-card__badge">{stageBadge(stage)}</span>}
              </div>

              <div className="stage-card__bottom">
                <h2>{isGirlfriend ? callStoryline(stage.index, name).place : stage.name}</h2>
                {/* 왜 못 고르는지는 스탬프가 말한다. 고를 수 있다는 건 아래 버튼이 말한다. */}
                {stage.isPlayable && isGirlfriend && <p>{name}와 추억이 있는 곳이에요</p>}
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
              stage.isPlayable ? ' is-playable' : ''
            }`}
          />
        ))}
      </div>

      {/*
        바로 걸지 않고 이야기부터 편다. 무엇을 해야 하는 판인지(목표)와 몇 번 만에
        해야 하는지(턴)를 통화 안에서 처음 보면 이미 늦다. 여자친구는 도전이 아니라
        그냥 만나는 거라 이야기를 다시 펴지 않는다.
      */}
      <div className="stage-picker__cta-bar">
        <button
          type="button"
          className={`stage-picker__cta${playable ? '' : ' is-locked'}`}
          disabled={!playable}
          onClick={() => {
            if (!selected || !selected.isPlayable) return
            if (isGirlfriend) start(selected)
            else setStoryStage(selected)
          }}
        >
          <Icon name={ctaIcon} size={15} filled bold />
          {ctaTitle}
        </button>
      </div>

      <CallStorylineSheet
        open={storyStage !== null}
        stage={storyStage}
        characterName={name}
        serverStory={storyStage ? (stageStories[storyStage.index] ?? null) : null}
        onStart={() => storyStage && start(storyStage)}
        onClose={() => setStoryStage(null)}
      />
    </div>
  )
}

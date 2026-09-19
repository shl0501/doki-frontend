import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react'
import { useNavigate, useParams } from 'react-router-dom'
import { Icon } from '../../components/Icon'
import { CallStorylineSheet } from '../../call/CallStorylineSheet'
import { callMediaCache } from '../../call/media/callMediaCache'
import { ensureAudioContext } from '../../call/rtc/audioContext'
import { characterApi } from '../../api/characterApi'
import type { CallStageOption } from '../../api/types'
import { previousStageName, stageBadge, startStage, type CallStage } from '../../domain/callStage'
import { buildCallStageCatalog, type CallStageCatalog } from '../../domain/callStageCatalog'
import { callStoryline } from '../../domain/callStoryline'
import { withParticle } from '../../domain/korean'
import { GIRLFRIEND_STAGE } from '../../config/constants'
import { useDragScroll } from '../../hooks/useDragScroll'
import { useSafeBack } from '../../hooks/useSafeBack'
import { useStageStore } from '../../stores/stageStore'
import './CallStagePickerPage.css'

/**
 * '어느 단계의 그녀를 만날지' 고르는 화면. iOS `CallStagePickerView` 대응.
 *
 * 단계 목록은 **서버 카탈로그**(`GET /characters/{id}` 의 `stages[]`)가 유일한 원본이다.
 * 예전엔 로컬 1..3 이름표 + 관계 단계로 카드를 만들었는데, 서버가 보너스(4+)와 잠금을 직접
 * 내려주는 지금은 그 추측이 서버와 어긋난다. 못 받으면 **fail-closed** — 카드 대신 "다시 시도".
 *
 * 단계마다 의상·장소가 통째로 다른 클립 세트가 한 벌씩 있다(ADR-0015). 가운데 온 카드가 그 단계의
 * 미리보기 영상을 튼다. **영상은 지금 도전하는 단계 하나만 받는다** — 옆 카드는 사진이면 충분하다.
 *
 * ### AudioContext 는 여기서 만든다
 * 통화 시작 버튼이 통화 흐름의 **첫 사용자 제스처**다. 여기서 만들지 않으면 통화 화면의
 * AudioContext 가 `suspended` 로 태어나 WebRTC 소리가 아예 안 난다.
 */
type LoadState = 'loading' | 'failed' | 'loaded'

export default function CallStagePickerPage() {
  const { characterId = '' } = useParams()
  const navigate = useNavigate()
  const safeBack = useSafeBack(`/characters/${characterId}`)
  const numericId = Number.parseInt(characterId, 10)

  const applyStage = useStageStore((state) => state.applyOne)
  const isGirlfriend = useStageStore((state) => state.stages[characterId] === GIRLFRIEND_STAGE)

  const [loadState, setLoadState] = useState<LoadState>('loading')
  const [reloadId, setReloadId] = useState(0)
  const [catalog, setCatalog] = useState<CallStageCatalog | null>(null)
  const [options, setOptions] = useState<CallStageOption[]>([])
  const [name, setName] = useState('')
  const [posterUrl, setPosterUrl] = useState<string | null>(null)
  /** 단계별 미리보기 영상. 실제 video 요소는 가운데 선택된 카드 하나에만 만든다. */
  const [clipUrls, setClipUrls] = useState<Record<number, string>>({})
  const [cacheGeneration, setCacheGeneration] = useState(0)
  const [storyStage, setStoryStage] = useState<CallStage | null>(null)
  const [centeredIndex, setCenteredIndex] = useState<number | null>(null)

  const track = useRef<HTMLDivElement | null>(null)
  const trackDrag = useDragScroll<HTMLDivElement>('x')
  const didCenter = useRef(false)

  const stages = useMemo(() => catalog?.stages ?? [], [catalog])
  const optionOf = useCallback((index: number) => options.find((option) => option.index === index) ?? null, [options])

  /* ------------------------------ 로드 ------------------------------ */

  useEffect(() => {
    if (!Number.isFinite(numericId)) return
    const controller = new AbortController()
    setLoadState('loading')
    setCatalog(null)
    setClipUrls({})
    didCenter.current = false

    void characterApi
      .profile(numericId, controller.signal)
      .then((detail) => {
        const loaded = buildCallStageCatalog(detail)
        setName(detail.name ?? '')
        setPosterUrl(detail.profile_photo_url)
        setOptions(detail.stages ?? [])
        if (detail.stage !== undefined) applyStage(characterId, detail.stage)
        setCatalog(loaded)

        // 지금 도전할 수 있는 자리에서 시작한다(iOS loadCatalog: firstPlayable → 마지막 열린 → 첫).
        const start =
          loaded.firstPlayable ?? [...loaded.stages].reverse().find((stage) => stage.isUnlocked) ?? loaded.stages[0] ?? null
        setCenteredIndex(start?.index ?? null)

        // 서버가 준 단계별 미리보기 주소는 모두 보관한다. 다만 동시에 내려받지 않고,
        // 현재 가운데 온 카드만 아래 effect에서 예열한다.
        const urls: Record<number, string> = {}
        for (const stage of loaded.stages) {
          const raw = detail.stage_preview_urls?.[String(stage.index)]
          if (raw) urls[stage.index] = raw
          else if (stage.index === 1 && detail.profile_video_url) urls[stage.index] = detail.profile_video_url
        }
        setClipUrls(urls)
        if (start && urls[start.index]) callMediaCache.prefetch([urls[start.index]])
        setLoadState('loaded')
      })
      .catch(() => {
        if (controller.signal.aborted) return
        setLoadState('failed')
      })
    return () => controller.abort()
  }, [applyStage, characterId, numericId, reloadId])

  useEffect(() => callMediaCache.onChange(() => setCacheGeneration((v) => v + 1)), [])

  // 옆 카드를 선택하면 그 단계의 영상만 받는다. 나머지 단계는 사진으로 남겨
  // 동시에 여러 영상을 여는 비용 없이 선택한 카드가 바로 움직이게 한다.
  useEffect(() => {
    if (centeredIndex === null) return
    const remote = clipUrls[centeredIndex]
    if (remote) callMediaCache.prefetch([remote])
  }, [centeredIndex, clipUrls])

  /* ------------------------- 가로 캐러셀 중심 ------------------------- */

  /** 트랙의 현재 스크롤을 기준으로 카드 중심을 정확히 맞춘다.
   * offsetLeft는 데스크톱 셸에서 트랙이 아닌 바깥 offsetParent 기준이 될 수 있다. */
  const centeredScrollLeft = useCallback((node: HTMLDivElement, card: HTMLElement) => {
    const trackRect = node.getBoundingClientRect()
    const cardRect = card.getBoundingClientRect()
    return node.scrollLeft + cardRect.left + cardRect.width / 2 - (trackRect.left + trackRect.width / 2)
  }, [])

  useLayoutEffect(() => {
    const node = track.current
    if (!node || didCenter.current || centeredIndex === null || loadState !== 'loaded') return
    const card = node.querySelector<HTMLElement>(`[data-stage="${centeredIndex}"]`)
    if (!card) return
    didCenter.current = true
    // 레이아웃 직후, 페인트 전에 맞춰 잠긴 옆 카드가 먼저 보이지 않게 한다.
    node.scrollLeft = centeredScrollLeft(node, card)
  }, [centeredIndex, loadState, clipUrls, centeredScrollLeft])

  const onScroll = useCallback(() => {
    const node = track.current
    if (!node) return
    const trackRect = node.getBoundingClientRect()
    const center = trackRect.left + trackRect.width / 2
    let best: { index: number; distance: number } | null = null
    for (const card of node.querySelectorAll<HTMLElement>('[data-stage]')) {
      const cardRect = card.getBoundingClientRect()
      const distance = Math.abs(cardRect.left + cardRect.width / 2 - center)
      const index = Number.parseInt(card.dataset.stage ?? '0', 10)
      if (!best || distance < best.distance) best = { index, distance }
    }
    if (best && best.index !== centeredIndex) setCenteredIndex(best.index)
  }, [centeredIndex])

  const scrollToStage = (index: number) => {
    const node = track.current
    const card = node?.querySelector<HTMLElement>(`[data-stage="${index}"]`)
    if (!node || !card) return
    // 클릭 자체가 선택이다. smooth scroll의 onScroll을 기다리면 브라우저에 따라
    // 선택값이 안 바뀌거나 한 박자 늦어 영상이 이전 카드에 남는다.
    setCenteredIndex(index)
    node.scrollTo({ left: centeredScrollLeft(node, card), behavior: 'smooth' })
  }

  /* ------------------------------ 시작 ------------------------------ */

  const start = useCallback(
    (stage: CallStage) => {
      if (!stage.isPlayable) return
      ensureAudioContext()
      setStoryStage(null)
      navigate(`/call/${characterId}/connecting?stage=${stage.index}`)
    },
    [characterId, navigate],
  )

  const selected = stages.find((stage) => stage.index === centeredIndex) ?? startStage(stages)
  const playable = selected?.isPlayable ?? false
  const selectedPosition = selected ? stages.findIndex((stage) => stage.index === selected.index) : -1
  const previousStage = selectedPosition > 0 ? stages[selectedPosition - 1] : null
  const nextStage = selectedPosition >= 0 && selectedPosition < stages.length - 1 ? stages[selectedPosition + 1] : null

  const ctaTitle = !selected
    ? '통화하기'
    : selected.isCleared
      ? '클리어한 이야기예요'
      : !selected.isUnlocked
        ? (() => {
            const previous = previousStageName(selected)
            return previous ? `${withParticle(previous, '을', '를')} 넘겨야 열려요` : '아직 잠긴 단계예요'
          })()
        : isGirlfriend
          ? '여기서 만나기'
          : '스테이지 도전하기'
  const ctaIcon = !selected ? 'videocam' : selected.isCleared ? 'check_circle' : selected.isUnlocked ? 'videocam' : 'lock'

  return (
    <div className="stage-picker">
      <header className="stage-picker__header">
        <button type="button" className="stage-picker__back" aria-label="뒤로" onClick={safeBack}>
          <Icon name="chevron_left" size={22} bold />
        </button>
        <div className="stage-picker__heading">
          <h1>도전 중인 스테이지</h1>
          {name && <p>{withParticle(name, '과', '와')} 이어질 이야기를 시작해 보세요</p>}
        </div>
      </header>

      {loadState === 'loading' && (
        <div className="stage-picker__state">
          <div className="spinner spinner--page" style={{ margin: 0 }} />
          <span>스테이지를 불러오는 중이에요</span>
        </div>
      )}

      {loadState === 'failed' && (
        <div className="stage-picker__state">
          <strong>스테이지를 불러오지 못했어요</strong>
          <button type="button" className="stage-picker__retry" onClick={() => setReloadId((v) => v + 1)}>
            다시 시도
          </button>
        </div>
      )}

      {loadState === 'loaded' && (
        <>
          <div className="stage-picker__carousel">
            <div
              className="stage-picker__track"
              ref={track}
              onScroll={onScroll}
              data-cache-generation={cacheGeneration}
              {...trackDrag}
            >
              {stages.map((stage) => {
                const isCentered = stage.index === centeredIndex
                const remote = clipUrls[stage.index]
                const src = isCentered && remote ? callMediaCache.playbackUrl(remote) : null
                const photo = optionOf(stage.index)?.photo_url ?? posterUrl

                return (
                  <button
                    key={stage.index}
                    type="button"
                    data-stage={stage.index}
                    className={`stage-card${isCentered ? ' is-centered' : ''}${stage.isPlayable ? ' is-playable' : ''}`}
                    onClick={() => {
                      // 옆 카드를 눌렀을 땐 이야기부터 펼치지 않는다. 걸쳐 보이던 걸 끌어오는 게 먼저다.
                      if (isCentered) setStoryStage(stage)
                      else scrollToStage(stage.index)
                    }}
                  >
                  <div className="stage-card__rule-head">
                    <span>CHAPTER {String(stage.index).padStart(2, '0')}</span>
                    <span>
                      {stage.isCleared ? '완료' : stage.isPlayable ? '도전 가능' : '잠김'}
                    </span>
                  </div>

                  <div className="stage-card__visual">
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
                      <img className="stage-card__media" src={photo} alt="" />
                    ) : (
                      <div className="stage-card__media stage-card__media--blank" />
                    )}

                    <div className="stage-card__scrim" />
                    {!stage.isPlayable && <div className="stage-card__lock-dim" />}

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
                            return previous ? `${withParticle(previous, '을', '를')} 먼저 넘겨야 열려요` : '아직 열리지 않은 이야기예요'
                          })()}
                        </p>
                      </div>
                    ) : null}

                    <div className="stage-card__top">
                      {!isGirlfriend && <span className="stage-card__badge">{stageBadge(stage)}</span>}
                    </div>
                  </div>

                  <div className="stage-card__content">
                    <h2>{isGirlfriend ? callStoryline(stage.index, name).place : stage.name}</h2>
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

            {stages.length > 1 && (
              <nav className="stage-picker__nav" aria-label="스테이지 이동">
                <button
                  type="button"
                  aria-label="이전 스테이지"
                  disabled={!previousStage}
                  onClick={() => previousStage && scrollToStage(previousStage.index)}
                >
                  <Icon name="chevron_left" size={28} bold />
                </button>
                <button
                  type="button"
                  aria-label="다음 스테이지"
                  disabled={!nextStage}
                  onClick={() => nextStage && scrollToStage(nextStage.index)}
                >
                  <Icon name="chevron_right" size={28} bold />
                </button>
              </nav>
            )}
          </div>

          <div className="stage-picker__dots">
            {stages.map((stage) => (
              <span
                key={stage.index}
                className={`stage-picker__dot${stage.index === centeredIndex ? ' is-on' : ''}${stage.isPlayable ? ' is-playable' : ''}`}
              />
            ))}
          </div>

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
        </>
      )}

      <CallStorylineSheet
        open={storyStage !== null}
        stage={storyStage}
        characterName={name}
        serverStory={storyStage ? (optionOf(storyStage.index)?.story ?? null) : null}
        introPages={storyStage ? (optionOf(storyStage.index)?.intro ?? []) : []}
        stagePhoto={storyStage ? (optionOf(storyStage.index)?.photo_url ?? posterUrl) : posterUrl}
        // 카드가 틀던 그 클립을 그대로 넘긴다 — 대개 캐시에 있어 새로 받지 않는다(iOS c81d6ec).
        stageVideo={storyStage ? (clipUrls[storyStage.index] ?? null) : null}
        onStart={() => storyStage && start(storyStage)}
        onClose={() => setStoryStage(null)}
      />
    </div>
  )
}

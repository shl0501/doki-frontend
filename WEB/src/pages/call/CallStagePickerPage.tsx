import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState, type CSSProperties } from 'react'
import { useLocation, useNavigate, useParams } from 'react-router-dom'
import { Icon } from '../../components/Icon'
import { CallStorylineSheet } from '../../call/CallStorylineSheet'
import { callMediaCache } from '../../call/media/callMediaCache'
import { ensureAudioContext } from '../../call/rtc/audioContext'
import { callApi } from '../../api/callApi'
import { characterApi } from '../../api/characterApi'
import { conversationApi } from '../../api/conversationApi'
import type { CallStageOption } from '../../api/types'
import { previousStageName, stageBadge, stageDisplayName, startStage, type CallStage } from '../../domain/callStage'
import { buildCallStageCatalog, type CallStageCatalog } from '../../domain/callStageCatalog'
import { callStoryline } from '../../domain/callStoryline'
import { useDragScroll } from '../../hooks/useDragScroll'
import { useSafeBack } from '../../hooks/useSafeBack'
import { useStageStore } from '../../stores/stageStore'
import { useGirlfriendStage } from '../../stores/remoteConfigStore'
import { useLocale } from '../../i18n/LocaleProvider'
import type { AppLocale } from '../../i18n/locale'
import { memberApi } from '../../api/memberApi'
import { useAuthStore } from '../../stores/authStore'
import { callLanguageBlockOf, type VoiceLanguageUnavailable } from '../../domain/callVoiceLanguage'
import { CallLanguageDialog } from '../../call/CallLanguageDialog'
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
 * ### 이어서 하기
 * 고백·직접 끊기 없이 나간 판은 서버에 열려 있다(api-svc 3ba5ad4). 대화 목록의 `active_call` 로 그 판을
 * 찾고 `GET /calls/{id}` 로 내 발화가 있는지·남은 턴을 확인해, 그 단계의 버튼을 "이어서 하기"로 바꾼다.
 * 누르면 이야기를 다시 읽히지 않고 바로 연결한다 — 통화 화면이 같은 판을 받아 전사를 깐다.
 * 확인에 실패하면 평소 버튼 그대로다. 어느 길로 들어가든 서버가 같은 판을 돌려주므로 이 표시는 안내일 뿐이다.
 *
 * ### AudioContext 는 여기서 만든다
 * 통화 시작 버튼이 통화 흐름의 **첫 사용자 제스처**다. 여기서 만들지 않으면 통화 화면의
 * AudioContext 가 `suspended` 로 태어나 WebRTC 소리가 아예 안 난다.
 */
type LoadState = 'loading' | 'failed' | 'loaded'
type UnlockPhase = 'idle' | 'preparing' | 'clearing' | 'sliding' | 'unlocking' | 'revealed'

/** 이어서 할 수 있는 열린 판. `stage` 는 그 통화가 도전 중인 단계(mission_stage). */
interface ResumableCall {
  callId: number
  stage: number | null
  turnsRemaining: number | null
}

interface StageUnlockTransition {
  completedStageIndex: number
  unlockedStageIndex: number
}

export default function CallStagePickerPage() {
  const { locale, setLocale, t } = useLocale()
  const { characterId = '' } = useParams()
  const navigate = useNavigate()
  const location = useLocation()
  const safeBack = useSafeBack(`/characters/${characterId}`)
  const numericId = Number.parseInt(characterId, 10)
  const transition = (location.state as { stageUnlockTransition?: StageUnlockTransition } | null)?.stageUnlockTransition ?? null
  /** 바로 걸기(`openVideoCall`)가 언어 때문에 여기로 돌려보낸 단계. 로드되면 안내를 띄운다. */
  const languageBlockedStage = (location.state as { callLanguageBlockedStage?: number } | null)?.callLanguageBlockedStage ?? null
  const isMember = useAuthStore((state) => state.status === 'member')

  const applyStage = useStageStore((state) => state.applyOne)
  const girlfriendStage = useGirlfriendStage()
  const isGirlfriend = useStageStore((state) => state.stages[characterId] === girlfriendStage)

  const [loadState, setLoadState] = useState<LoadState>('loading')
  const [reloadId, setReloadId] = useState(0)
  const [catalog, setCatalog] = useState<CallStageCatalog | null>(null)
  const [options, setOptions] = useState<CallStageOption[]>([])
  const [name, setName] = useState('')
  const [posterUrl, setPosterUrl] = useState<string | null>(null)
  /** 단계별 영상 주소. 카드는 늘 사진만 보이고(영상 재생 안 함), 영상은 이야기 표지(photo_chat)에서만 쓴다. */
  const [clipUrls, setClipUrls] = useState<Record<number, string>>({})
  const [storyStage, setStoryStage] = useState<CallStage | null>(null)
  /** 이야기 시트를 열 때 정한 표지 영상 주소. 열려 있는 동안 바꾸지 않는다(캐시가 끝나도 영상이 처음부터 다시 돌지 않게). */
  const [storyClip, setStoryClip] = useState<string | null>(null)
  const warmController = useRef<AbortController | null>(null)
  const [centeredIndex, setCenteredIndex] = useState<number | null>(null)
  const [unlockPhase, setUnlockPhase] = useState<UnlockPhase>(transition ? 'preparing' : 'idle')
  const [resumable, setResumable] = useState<ResumableCall | null>(null)
  /** "처음부터 다시"는 진행을 버린다 — 한 번 누르면 확인 문구로 바뀌고, 다시 눌러야 판을 닫는다.
   * 확인은 누른 그 카드에만 유효하다 — 다른 카드로 옮기면 저절로 풀린다. */
  const [restartConfirmStage, setRestartConfirmStage] = useState<number | null>(null)
  const [restartClosing, setRestartClosing] = useState(false)
  /** 이 캐릭터와 통화할 수 있는 언어(프로필 `call_locales`). null 이면 언어로 막지 않는다. */
  const [callLocales, setCallLocales] = useState<string[] | null>(null)
  /** 지금 언어로는 통화할 수 없다 — 연결 화면으로 가기 전에 언어를 바꾸게 한다. */
  const [languageBlock, setLanguageBlock] = useState<{ block: VoiceLanguageUnavailable; stageIndex: number } | null>(null)
  const [switchingLanguage, setSwitchingLanguage] = useState(false)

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
        setCallLocales(Array.isArray(detail.call_locales) ? detail.call_locales : null)
        if (detail.stage !== undefined) applyStage(characterId, detail.stage)
        setCatalog(loaded)

        // 지금 도전할 수 있는 자리에서 시작한다(iOS loadCatalog: firstPlayable → 마지막 열린 → 첫).
        const transitionStart = transition
          ? loaded.stages.find((stage) => stage.index === transition.completedStageIndex) ?? null
          : null
        const start =
          transitionStart ?? loaded.firstPlayable ?? [...loaded.stages].reverse().find((stage) => stage.isUnlocked) ?? loaded.stages[0] ?? null
        setCenteredIndex(start?.index ?? null)

        // 서버가 준 단계별 영상 주소는 보관만 한다. 피커에서는 받지 않고, 이야기 시트를 열 때 그 단계 것만 받는다.
        const urls: Record<number, string> = {}
        for (const stage of loaded.stages) {
          const raw = detail.stage_preview_urls?.[String(stage.index)]
          if (raw) urls[stage.index] = raw
          else if (stage.index === 1 && detail.profile_video_url) urls[stage.index] = detail.profile_video_url
        }
        setClipUrls(urls)
        setLoadState('loaded')
      })
      .catch(() => {
        if (controller.signal.aborted) return
        setLoadState('failed')
      })
    return () => controller.abort()
  }, [applyStage, characterId, numericId, reloadId, transition])

  // 나갔다 돌아온 판이 있는가. 여자친구 자유 통화는 이어하기 대상이 아니다.
  useEffect(() => {
    setResumable(null)
    if (!Number.isFinite(numericId) || isGirlfriend) return
    const controller = new AbortController()
    void (async () => {
      try {
        const rows = await conversationApi.list(controller.signal)
        const active = rows.find((row) => row.character_id === numericId)?.active_call
        if (!active) return
        const detail = await callApi.detail(active.call_id, controller.signal)
        const session = detail.session
        // 서버가 `resumed` 로 돌려주는 조건과 같다 — 내 발화가 한 번이라도 있고 run 이 살아 있다.
        // 첫 마디만 듣고 나간 판은 새로 시작하는 것과 같아 이야기부터 보여 준다.
        if (!session || !session.turns_used || !['ACTIVE', 'RESOLVING'].includes(session.run_status)) return
        setResumable({ callId: active.call_id, stage: detail.mission_stage ?? active.mission_stage, turnsRemaining: session.turns_remaining })
      } catch {
        // 확인 못 하면 평소대로 — 통화 화면에 들어가면 서버가 어차피 같은 판을 돌려준다.
      }
    })()
    return () => controller.abort()
  }, [isGirlfriend, numericId, reloadId])

  /**
   * 이야기 시트(그리고 그 안의 도전 버튼)를 열 수 있는 카드인가. 2026-10-21
   * 도전 중에는 지금 도전할 단계만 — 깬 단계를 열면 시트의 시작 버튼으로 같은 단계를 다시 도전하게 되고
   * 크레딧까지 나간다. 여자친구는 단계가 만날 장소라 예전 그대로 연다.
   */
  const opensStory = (stage: CallStage) => (isGirlfriend ? stage.isUnlocked || stage.isCleared : stage.isPlayable)

  /** 이야기 시트를 연다. 그 단계 영상만 이때 받기 시작해 photo_chat 표지 영상이 빨리 돈다. */
  const openStory = useCallback((stage: CallStage) => {
    const remote = clipUrls[stage.index]
    if (remote) callMediaCache.prefetch([remote])
    // 이미 받아 둔 게 있으면 그 사본을, 아니면 원격 주소를 바로 재생한다.
    setStoryClip(remote ? callMediaCache.playbackUrl(remote) : null)
    setStoryStage(stage)
  }, [clipUrls])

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

  const scrollToStage = useCallback((index: number, behavior: ScrollBehavior = 'smooth') => {
    const node = track.current
    const card = node?.querySelector<HTMLElement>(`[data-stage="${index}"]`)
    if (!node || !card) return
    // 클릭 자체가 선택이다. smooth scroll의 onScroll을 기다리면 브라우저에 따라
    // 선택값이 안 바뀌거나 한 박자 늦어 영상이 이전 카드에 남는다.
    setCenteredIndex(index)
    node.scrollTo({ left: centeredScrollLeft(node, card), behavior })
  }, [centeredScrollLeft])

  // iOS와 같은 성공 시퀀스: 완료 카드에서 CLEAR를 보여 준 뒤 다음 카드로 이동해 UNLOCK.
  useEffect(() => {
    if (!transition || loadState !== 'loaded' || stages.length === 0) return
    const completedExists = stages.some((stage) => stage.index === transition.completedStageIndex)
    const unlockedExists = stages.some((stage) => stage.index === transition.unlockedStageIndex)
    if (!completedExists || !unlockedExists) {
      setUnlockPhase('idle')
      navigate(location.pathname, { replace: true, state: null })
      return
    }

    let cancelled = false
    const wait = (milliseconds: number) => new Promise<void>((resolve) => window.setTimeout(resolve, milliseconds))
    void (async () => {
      setUnlockPhase('preparing')
      scrollToStage(transition.completedStageIndex, 'auto')
      await wait(420)
      if (cancelled) return
      setUnlockPhase('clearing')
      await wait(1650)
      if (cancelled) return
      setUnlockPhase('sliding')
      scrollToStage(transition.unlockedStageIndex)
      await wait(920)
      if (cancelled) return
      setUnlockPhase('unlocking')
      await wait(1400)
      if (cancelled) return
      setUnlockPhase('revealed')
      await wait(360)
      if (cancelled) return
      setUnlockPhase('idle')
      navigate(location.pathname, { replace: true, state: null })
    })()
    return () => { cancelled = true }
  }, [loadState, location.pathname, navigate, scrollToStage, stages, transition])

  /* ------------------------------ 시작 ------------------------------ */

  const start = useCallback(
    (stage: CallStage) => {
      if (!stage.isPlayable) return
      ensureAudioContext()
      // 지금 언어로 통화할 수 없으면 회선을 열기 전에 막는다 — 열고 나서 409 를 받으면 통화 화면에 갇힌다.
      const block = callLanguageBlockOf(callLocales, locale)
      if (block) {
        setLanguageBlock({ block, stageIndex: stage.index })
        return
      }
      navigate(`/call/${characterId}/connecting?stage=${stage.index}`)
      setStoryStage(null)
    },
    [callLocales, characterId, locale, navigate],
  )

  // 바로 걸기가 언어 때문에 돌려보냈다 — 로드가 끝나면 그 단계로 안내를 띄운다(닫으면 다시 안 띄운다).
  const [redirectDismissed, setRedirectDismissed] = useState(false)
  const shownLanguageBlock = useMemo(() => {
    if (languageBlock) return languageBlock
    if (loadState !== 'loaded' || languageBlockedStage === null || redirectDismissed) return null
    const block = callLanguageBlockOf(callLocales, locale)
    return block ? { block, stageIndex: languageBlockedStage } : null
  }, [callLocales, languageBlock, languageBlockedStage, loadState, locale, redirectDismissed])
  const closeLanguageBlock = useCallback(() => {
    setLanguageBlock(null)
    setRedirectDismissed(true)
  }, [])

  /** 통화할 수 있는 언어로 바꾸고 고른 단계로 건다. 바꾸는 법은 통화 화면의 언어 바꾸기와 같다. */
  const switchLanguageAndStart = useCallback(async (next: AppLocale) => {
    if (!shownLanguageBlock || switchingLanguage) return
    setSwitchingLanguage(true)
    setLocale(next)
    try {
      if (isMember) await memberApi.updatePreferences({ preferred_locale: next }).catch(() => undefined)
      const stageIndex = shownLanguageBlock.stageIndex
      setLanguageBlock(null)
      setRedirectDismissed(true)
      setStoryStage(null)
      navigate(`/call/${characterId}/connecting?stage=${stageIndex}`)
    } finally {
      setSwitchingLanguage(false)
    }
  }, [characterId, isMember, navigate, setLocale, shownLanguageBlock, switchingLanguage])

  const warmStage = useCallback((stage: CallStage) => {
    if (!Number.isFinite(numericId)) return
    warmController.current?.abort()
    const controller = new AbortController()
    warmController.current = controller
    void Promise.all([
      callApi.clips(numericId, stage.index, controller.signal),
      callApi.actions(numericId, stage.index, controller.signal).catch(() => []),
    ]).then(([clips, actions]) => {
      if (controller.signal.aborted) return
      const ordered = [
        ...clips.reaction.filter(clip => /greet|wave|bow/.test(clip.clip_key)).map(clip => clip.url),
        ...(clips.idle?.good ?? []).map(clip => clip.url),
        ...clips.speaking.map(clip => clip.url),
        ...actions.map(action => action.url).filter(Boolean),
        ...clips.reaction.map(clip => clip.url),
        ...clips.followup.map(clip => clip.url),
      ].filter(Boolean)
      callMediaCache.startDraining([...new Set(ordered)])
    }).catch(() => {})
  }, [numericId])

  const selected = stages.find((stage) => stage.index === centeredIndex) ?? startStage(stages)
  const playable = selected?.isPlayable ?? false
  // 단계를 못 받았으면(mission_stage null) 지금 도전 가능한 단계의 판으로 본다.
  const resumesSelected = Boolean(
    resumable && selected?.isPlayable &&
      (resumable.stage === null ? selected.index === startStage(stages)?.index : resumable.stage === selected.index),
  )
  const selectedPosition = selected ? stages.findIndex((stage) => stage.index === selected.index) : -1
  const previousStage = selectedPosition > 0 ? stages[selectedPosition - 1] : null
  const nextStage = selectedPosition >= 0 && selectedPosition < stages.length - 1 ? stages[selectedPosition + 1] : null

  const ctaTitle = !selected
    ? t('common.call')
    : selected.isCleared
      ? t('stage.cleared')
      : !selected.isUnlocked
        ? (() => {
            const previous = previousStageName(selected, t)
            return previous ? t('stage.lockedCta', { previous }) : t('stage.lockedStage')
          })()
        : isGirlfriend
          ? t('stage.meetHere')
          : resumesSelected
            ? (resumable?.turnsRemaining != null ? t('stage.resumeTurnsLeft', { n: resumable.turnsRemaining }) : t('stage.resume'))
            : t('stage.challenge')
  const restartConfirming = selected != null && restartConfirmStage === selected.index
  const restartTitle = t(restartConfirming ? 'stage.restartConfirm' : 'stage.restart')

  /** 열린 판을 닫고 이 단계를 새로 시작한다. 닫힌 걸 확인한 뒤에야 이야기를 연다. */
  const restartSelected = async () => {
    if (!selected || !resumable) return
    if (!restartConfirming) {
      setRestartConfirmStage(selected.index)
      return
    }
    if (restartClosing) return
    setRestartClosing(true)
    const closed = await callApi.abandonAndWait(resumable.callId)
    setRestartClosing(false)
    setRestartConfirmStage(null)
    if (!closed) return
    setResumable(null)
    openStory(selected)
  }

  const ctaIcon = !selected ? 'videocam' : selected.isCleared ? 'check_circle' : selected.isUnlocked ? 'videocam' : 'lock'

  return (
    <div className={`stage-picker${unlockPhase !== 'idle' ? ' is-transitioning' : ''}`}>
      <header className="stage-picker__header">
        <button type="button" className="stage-picker__back" aria-label={t('common.back')} disabled={unlockPhase !== 'idle'} onClick={safeBack}>
          <Icon name="chevron_left" size={22} bold />
        </button>
        <div className="stage-picker__heading">
          <h1>{t('stage.pickerTitle')}</h1>
          {name && <p>{t('stage.pickerLead', { name })}</p>}
        </div>
      </header>

      {loadState === 'loading' && (
        <div className="stage-picker__state">
          <div className="spinner spinner--page" style={{ margin: 0 }} />
          <span>{t('stage.loading')}</span>
        </div>
      )}

      {loadState === 'failed' && (
        <div className="stage-picker__state">
          <strong>{t('stage.loadFailed')}</strong>
          <button type="button" className="stage-picker__retry" onClick={() => setReloadId((v) => v + 1)}>
            {t('common.retry')}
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
              {...trackDrag}
            >
              {stages.map((stage) => {
                const isCentered = stage.index === centeredIndex
                const photo = optionOf(stage.index)?.photo_url ?? posterUrl
                const isCompletedTarget = transition?.completedStageIndex === stage.index
                const isUnlockedTarget = transition?.unlockedStageIndex === stage.index
                const hidesUnlockedState = Boolean(
                  isUnlockedTarget && !['idle', 'unlocking', 'revealed'].includes(unlockPhase),
                )
                const visuallyPlayable = stage.isPlayable && !hidesUnlockedState
                const showClear = isCompletedTarget && unlockPhase === 'clearing'
                const showUnlock = isUnlockedTarget && unlockPhase === 'unlocking'

                return (
                  <button
                    key={stage.index}
                    type="button"
                    data-stage={stage.index}
                    disabled={unlockPhase !== 'idle'}
                    className={`stage-card${isCentered ? ' is-centered' : ''}${visuallyPlayable ? ' is-playable' : ''}`}
                    onClick={() => {
                      // 옆 카드를 눌렀을 땐 이야기부터 펼치지 않는다. 걸쳐 보이던 걸 끌어오는 게 먼저다.
                      if (isCentered) {
                        if (opensStory(stage)) openStory(stage)
                      }
                      else scrollToStage(stage.index)
                    }}
                  >
                  <div className="stage-card__rule-head">
                    <span>CHAPTER {String(stage.index).padStart(2, '0')}</span>
                    <span>
                      {t(stage.isCleared ? 'stage.statusDone' : visuallyPlayable ? 'stage.statusPlayable' : 'stage.statusLocked')}
                    </span>
                  </div>

                  <div className="stage-card__visual">
                    {/* 카드는 영상을 재생하지 않는다 — 가운데 카드·해금 연출 중에도 늘 단계 사진. */}
                    {photo ? (
                      <img className="stage-card__media" src={photo} alt="" />
                    ) : (
                      <div className="stage-card__media stage-card__media--blank" />
                    )}

                    <div className="stage-card__scrim" />
                    {!visuallyPlayable && <div className="stage-card__lock-dim" />}

                    {showClear ? (
                      <StageTransitionEffect kind="clear" stage={stage.index} />
                    ) : showUnlock ? (
                      <StageTransitionEffect kind="unlock" stage={stage.index} />
                    ) : hidesUnlockedState ? (
                      <div className="stage-card__stamp">
                        <span className="stage-card__stamp-icon"><Icon name="lock" size={24} filled bold /></span>
                        <strong>{t('stage.statusLocked')}</strong>
                        <p>{t('stage.unlocking')}</p>
                      </div>
                    ) : stage.isCleared ? (
                      <div className="stage-card__stamp">
                        <span className="stage-card__stamp-icon is-cleared">
                          <Icon name="check" size={24} bold />
                        </span>
                        <strong>{t('stage.clearBadge')}</strong>
                        <p>{t('stage.alreadyPassed')}</p>
                      </div>
                    ) : !stage.isUnlocked ? (
                      <div className="stage-card__stamp">
                        <span className="stage-card__stamp-icon">
                          <Icon name="lock" size={24} filled bold />
                        </span>
                        <strong>{t('stage.statusLocked')}</strong>
                        <p>
                          {(() => {
                            const previous = previousStageName(stage, t)
                            return previous ? t('stage.lockedCard', { previous }) : t('stage.notOpenYet')
                          })()}
                        </p>
                      </div>
                    ) : null}

                    <div className="stage-card__top">
                      {!isGirlfriend && <span className="stage-card__badge">{stageBadge(stage)}</span>}
                    </div>
                  </div>

                  <div className="stage-card__content">
                    <h2>{isGirlfriend ? callStoryline(stage.index, name, t).place : stageDisplayName(stage, t)}</h2>
                    {visuallyPlayable && isGirlfriend && <p>{t('stage.memoryPlace', { name })}</p>}
                    {/* 깬 단계에는 붙이지 않는다 — 눌러도 열리지 않는다(opensStory). */}
                    {isCentered && opensStory(stage) && (
                      <span className="stage-card__story-hint">
                        <Icon name="menu_book" size={10} filled bold />
                        {t('stage.viewStory')}
                      </span>
                    )}
                  </div>
                  </button>
                )
              })}
            </div>

            {stages.length > 1 && (
              <nav className="stage-picker__nav" aria-label={t('stage.navAria')}>
                <button
                  type="button"
                  aria-label={t('stage.previousAria')}
                  disabled={!previousStage || unlockPhase !== 'idle'}
                  onClick={() => previousStage && scrollToStage(previousStage.index)}
                >
                  <Icon name="chevron_left" size={28} bold />
                </button>
                <button
                  type="button"
                  aria-label={t('stage.nextAria')}
                  disabled={!nextStage || unlockPhase !== 'idle'}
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
              disabled={!playable || unlockPhase !== 'idle'}
              onClick={() => {
                if (!selected || !selected.isPlayable) return
                // 이어서 하는 판은 이미 읽은 이야기를 다시 펼치지 않는다.
                if (isGirlfriend || resumesSelected) start(selected)
                else openStory(selected)
              }}
            >
              <Icon name={ctaIcon} size={15} filled bold />
              {ctaTitle}
            </button>
            {resumesSelected && !isGirlfriend && (
              <button
                type="button"
                className={`stage-picker__restart${restartConfirming ? ' is-confirm' : ''}`}
                disabled={restartClosing || unlockPhase !== 'idle'}
                onClick={() => { void restartSelected() }}
              >
                {restartTitle}
              </button>
            )}
          </div>
        </>
      )}

      <CallStorylineSheet
        open={storyStage !== null && unlockPhase === 'idle'}
        stage={storyStage}
        characterName={name}
        serverStory={storyStage ? (optionOf(storyStage.index)?.story ?? null) : null}
        introPages={storyStage ? (optionOf(storyStage.index)?.intro ?? []) : []}
        introPanels={storyStage ? (optionOf(storyStage.index)?.intro_panels ?? []) : []}
        stagePhoto={storyStage ? (optionOf(storyStage.index)?.photo_url ?? posterUrl) : posterUrl}
        avatarUrl={posterUrl}
        // 카드가 틀던 그 클립을 그대로 넘긴다 — 대개 캐시에 있어 새로 받지 않는다(iOS c81d6ec).
        stageVideo={storyStage ? storyClip : null}
        onStart={() => storyStage && start(storyStage)}
        onBegin={() => storyStage && warmStage(storyStage)}
        onPause={() => { warmController.current?.abort(); callMediaCache.stopDraining() }}
        onClose={() => { warmController.current?.abort(); callMediaCache.stopDraining(); setStoryStage(null) }}
      />
      {shownLanguageBlock && (
        <CallLanguageDialog
          block={shownLanguageBlock.block}
          name={name}
          switching={switchingLanguage}
          onSwitch={(next) => { void switchLanguageAndStart(next) }}
          onLeave={closeLanguageBlock}
        />
      )}
    </div>
  )
}

export function StageTransitionEffect({ kind, stage }: { kind: 'clear' | 'unlock'; stage: number }) {
  return (
    <div className={`stage-transition-effect is-${kind}`} aria-live="polite">
      <span className="stage-transition-effect__ring is-one" />
      <span className="stage-transition-effect__ring is-two" />
      <span className="stage-transition-effect__particles" aria-hidden="true">
        {Array.from({ length: 24 }, (_, index) => <i key={index} style={{ '--particle': index } as CSSProperties} />)}
      </span>
      <span className="stage-transition-effect__seal">
        <Icon name={kind === 'clear' ? 'check' : 'lock_open'} size={kind === 'clear' ? 32 : 48} filled bold />
      </span>
      <small>STAGE {String(stage).padStart(2, '0')}</small>
      <strong>{kind === 'clear' ? 'CLEAR!' : 'UNLOCK'}</strong>
    </div>
  )
}

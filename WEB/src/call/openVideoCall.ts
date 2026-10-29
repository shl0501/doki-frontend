import type { NavigateFunction } from 'react-router-dom'
import { characterApi } from '../api/characterApi'
import { routeForCall } from '../domain/callEntryPolicy'
import { buildCallStageCatalog } from '../domain/callStageCatalog'
import { callLanguageBlockOf } from '../domain/callVoiceLanguage'
import { remoteConfig } from '../stores/remoteConfigStore'
import { useStageStore } from '../stores/stageStore'
import { useToastStore } from '../stores/toastStore'
import { getLocale, translate } from '../i18n/locale'
import { ensureAudioContext } from './rtc/audioContext'
import { lastCallStage } from './lastCallStage'

/**
 * 통화 진입점 — iOS `ContentView.openVideoCall` 포팅.
 *
 * - 관계 캐시와 서버 단계를 `routeForCall` 로 병합한다. 캐시만으로 픽커가 확정되면 즉시 간다.
 *   캐시가 없으면(콜드 스타트) 프로필을 받아 온 뒤 가른다 — 예전엔 로컬만 보고 바로 픽커로 갔다.
 * - **여자친구는 픽커를 건너뛴다.** 서버 카탈로그에서 열린 단계 중 하나를 뽑아(직전 것 회피 —
 *   `lastCallStage.pick`) 바로 연결한다. `direct=1` 은 `/video` 까지 전달돼 새로고침 폴백 목적지를 가른다.
 * - **fail-closed**: 카탈로그 검증 실패·픽 실패는 픽커 폴백이 아니라 토스트다(iOS showCallEntryError).
 *   보너스 단계(4+)도 서버가 열었으면 그대로 뽑힌다(예전 1..3 clamp 삭제).
 * - 지금 언어로 통화할 수 없으면(프로필 `call_locales`) 연결하지 않고 단계 화면으로 보내 언어 안내를 띄운다.
 * - 중복 진입 무효화: 새 시도가 시작되면 지난 시도의 늦은 응답은 버린다(iOS attemptID).
 *
 * AudioContext 는 **제스처 안에서, 비동기 작업 전에** 만들어야 한다 — 프로필 fetch 를
 * 기다린 뒤에 만들면 브라우저가 사용자 제스처로 안 쳐 줘서 통화 소리가 잠긴다.
 */
let currentAttempt = 0

export async function openVideoCall(navigate: NavigateFunction, characterId: string | number) {
  const id = String(characterId)
  ensureAudioContext()

  const attempt = ++currentAttempt
  const alive = () => attempt === currentAttempt

  const cachedRaw = useStageStore.getState().stages[id]
  const cached = cachedRaw !== undefined ? cachedRaw : null
  const girlfriendStage = remoteConfig.girlfriendStage()
  if (routeForCall(cached, null, girlfriendStage) === 'stagePicker') {
    navigate(`/call/${id}/stage`)
    return
  }

  try {
    const numericId = Number.parseInt(id, 10)
    const detail = await characterApi.profile(numericId)
    if (!alive()) return

    const latestCached = useStageStore.getState().stages[id] ?? null
    const route = routeForCall(latestCached, detail.stage ?? null, girlfriendStage)
    if (route === 'stagePicker' || route === null) {
      if (detail.stage !== undefined) useStageStore.getState().applyOne(id, detail.stage)
      navigate(`/call/${id}/stage`)
      return
    }

    const catalog = buildCallStageCatalog(detail)
    const unlocked = catalog.stages.filter((stage) => stage.isUnlocked).map((stage) => stage.index)
    const picked = lastCallStage.pick(id, unlocked)
    const stage = picked === null ? null : catalog.stage(picked)
    if (!stage || !stage.isUnlocked) throw new Error('no playable stage')
    if (!alive()) return
    if (detail.stage !== undefined) useStageStore.getState().applyOne(id, detail.stage)
    // 지금 언어로 통화할 수 없으면 회선을 열지 않는다. 단계 화면이 언어 바꾸기 안내를 띄우고 그 단계로 건다.
    if (callLanguageBlockOf(detail.call_locales, getLocale())) {
      navigate(`/call/${id}/stage`, { state: { callLanguageBlockedStage: stage.index } })
      return
    }
    navigate(`/call/${id}/connecting?stage=${stage.index}&direct=1`)
  } catch {
    if (!alive()) return
    useToastStore.getState().show(translate(getLocale(), 'call.startFailed'))
  }
}

/** 화면이 바뀌어 진행 중이던 진입을 무효화할 때(iOS invalidateCallEntryAttempt). */
export function invalidateCallEntry(): void {
  currentAttempt += 1
}

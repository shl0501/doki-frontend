import type { NavigateFunction } from 'react-router-dom'
import { characterApi } from '../api/characterApi'
import { GIRLFRIEND_STAGE } from '../config/constants'
import { useStageStore } from '../stores/stageStore'
import { ensureAudioContext } from './rtc/audioContext'
import { lastCallStage } from './lastCallStage'

/**
 * 통화 진입점 — iOS `ContentView.openVideoCall` 포팅.
 *
 * - 비여자친구: 스테이지 픽커로 간다. 이 통화가 어느 단계에 도전하는지가 곧 미션이다.
 * - **여자친구는 픽커를 건너뛴다.** 단계는 더 이상 '관문'이 아니라 '오늘 어디서
 *   만날까'라서, 앱이 대신 뽑아(직전 것 회피 — `lastCallStage.pick`) 바로 연결한다.
 *   `direct=1` 이 `/video` 까지 전달돼 뒤로가기 깊이(-1)가 픽커 경유(-2)와 달라진다.
 *
 * AudioContext 는 **제스처 안에서, 비동기 작업 전에** 만들어야 한다 — 프로필 fetch 를
 * 기다린 뒤에 만들면 브라우저가 사용자 제스처로 안 쳐 줘서 통화 소리가 잠긴다.
 */
export async function openVideoCall(navigate: NavigateFunction, characterId: string | number) {
  const id = String(characterId)
  ensureAudioContext()

  const stage = useStageStore.getState().stages[id]
  const isGirlfriend = stage !== undefined && stage === GIRLFRIEND_STAGE
  if (!isGirlfriend) {
    navigate(`/call/${id}/stage`)
    return
  }

  // 여자친구 — 서버가 걸러 준 단계 목록에서 하나 뽑아 바로 건다.
  let available: number[] = []
  try {
    const numericId = Number.parseInt(id, 10)
    const detail = await characterApi.profile(numericId)
    available =
      detail.available_stages && detail.available_stages.length > 0
        ? detail.available_stages
        : (detail.stages ?? []).filter((option) => option.unlocked ?? true).map((o) => o.index)
  } catch {
    /* 목록을 못 받으면 픽커로 떨어진다 */
  }

  const picked = available.length > 0 ? lastCallStage.pick(id, available) : null
  // 보너스 스테이지(1..3 밖)가 뽑히면 픽커 폴백 — iOS 도 CallStage.all(1..3)에서
  // 못 찾아 같은 동작이라 버그까지 맞췄다.
  if (picked === null || picked < 1 || picked > GIRLFRIEND_STAGE) {
    navigate(`/call/${id}/stage`)
    return
  }
  navigate(`/call/${id}/connecting?stage=${picked}&direct=1`)
}

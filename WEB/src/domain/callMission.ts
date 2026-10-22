import { MAX_TURNS } from '../config/constants.ts'
import { GUEST_CALL_TURN_LIMIT_FALLBACK } from './guestGates.ts'
import type { CallStage } from './callStage.ts'

/**
 * 통화 한 판을 '미션'으로 본다. iOS `CallMission.swift` 대응.
 *
 * 게임 규칙(턴 한도 등)은 서버 app_config(`game.*`)가 원본이다. 도메인은 스토어를 import 하지
 * 않으므로 `int(key, fallback)` 읽기 함수를 인자로 받는다 — 화면은 `remoteConfig.int` 를 넘긴다.
 */
export type ConfigIntReader = (key: string, fallback: number) => number

const noConfig: ConfigIntReader = (_key, fallback) => fallback

/** 한 판에 쓸 수 있는 턴(game.call_turn_limit). 통화 화면 카운터와 진입 전 안내가 같은 값을 봐야 한다. */
export function turnLimit(read: ConfigIntReader = noConfig): number {
  return Math.max(1, read('game.call_turn_limit', MAX_TURNS))
}

/** 게스트가 앱 전체에서 말할 수 있는 턴(game.guest_call_turn_limit). */
export function guestTurnLimit(read: ConfigIntReader = noConfig): number {
  return Math.max(1, read('game.guest_call_turn_limit', GUEST_CALL_TURN_LIMIT_FALLBACK))
}

/**
 * 통화 중에는 서버 카탈로그에서 고른 실제 단계를 우선한다. 관계 단계는 이미 완료한 단계이므로,
 * 시작 단계가 없는 예전 진입 경로에서만 폴백으로 쓴다.
 */
export function stageIndex(activeStage: Pick<CallStage, 'index'> | null, completedRelationshipStage: number | null): number {
  return activeStage?.index ?? completedRelationshipStage ?? 1
}

/** 이번 통화에서 이뤄야 할 목표(번역 키). 명령형으로 적어 '미션'임이 드러나게 한다. */
export function missionObjective(stage: number): string {
  switch (stage) {
    case 0:
    case 1:
      return 'call.mission.objectiveAcquainting'
    case 2:
      return 'call.mission.objectiveFlirting'
    default:
      return 'call.mission.objectiveGirlfriend'
  }
}

/** 여자친구가 되는 마지막 단계(3단계 이상)인가. */
export function isFinalMissionStage(stage: number): boolean {
  return stage >= 3
}

/**
 * `stage` 단계를 막 통과했을 때 "미션 성공!" 아래 한 줄(번역 키). 마지막 단계만 있다.
 * 앞 단계에 박혀 있던 "함께 뮤지컬을…" 같은 문구는 캐릭터마다 맞지 않아 뺐다(대표 지시 2026-10-21).
 */
export function missionSuccessLine(stage: number): string | null {
  return isFinalMissionStage(stage) ? 'call.mission.unlockedGirlfriend' : null
}

/** `missionObjective`·`missionSuccessLine` 이 돌려줄 수 있는 번역 키 전부. */
export const MISSION_KEYS: readonly string[] = [
  ...[1, 2, 3].map(missionObjective),
  ...[1, 2, 3].flatMap((stage) => missionSuccessLine(stage) ?? []),
]

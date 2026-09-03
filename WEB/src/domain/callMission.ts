import { CONFESS_AFTER_TURNS, MAX_TURNS } from '../config/constants.ts'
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

/** 고백이 열리는 최소 소모 턴(game.confess_after_turns). */
export function confessAfterTurns(read: ConfigIntReader = noConfig): number {
  return Math.max(0, read('game.confess_after_turns', CONFESS_AFTER_TURNS))
}

/**
 * 통화 중에는 서버 카탈로그에서 고른 실제 단계를 우선한다. 관계 단계는 이미 완료한 단계이므로,
 * 시작 단계가 없는 예전 진입 경로에서만 폴백으로 쓴다.
 */
export function stageIndex(activeStage: Pick<CallStage, 'index'> | null, completedRelationshipStage: number | null): number {
  return activeStage?.index ?? completedRelationshipStage ?? 1
}

/** 헤더 배지 — "스테이지 N". 보너스(4+)도 그대로 보인다(1..3 으로 clamp 하지 않는다). */
export function stageBadgeText(activeStage: Pick<CallStage, 'index'> | null, completedRelationshipStage: number | null): string {
  return `스테이지 ${stageIndex(activeStage, completedRelationshipStage)}`
}

export interface MissionNext {
  title: string
  /** Material Symbols 이름 (iOS 의 theatermasks.fill / heart.fill 대응) */
  icon: string
}

export interface MissionReward {
  /** 이번 미션을 깬 결과 — 무엇이 가능해졌는지. */
  unlocked: string
  /** 다음에 할 미션. 마지막 단계면 null. */
  next: MissionNext | null
}

/** 이번 통화에서 이뤄야 할 목표. 명령형으로 적어 '미션'임이 드러나게 한다. */
export function missionObjective(stage: number): string {
  switch (stage) {
    case 0:
    case 1:
      return '알아가는 사이가 되어라'
    case 2:
      return '썸타는 사이가 되어라'
    default:
      return '여자친구가 되어라'
  }
}

/** `stage` 단계를 막 통과했을 때의 보상과 다음 미션. */
export function missionReward(stage: number): MissionReward {
  switch (stage) {
    case 0:
    case 1:
      return {
        unlocked: '함께 뮤지컬을 보러갈 수 있게 되었어요',
        next: { title: '뮤지컬 보러가기', icon: 'theater_comedy' },
      }
    case 2:
      return {
        unlocked: '서로를 더 알아가는 사이가 되었어요',
        next: { title: '고백하기', icon: 'favorite' },
      }
    default:
      return { unlocked: '여자친구가 되었어요', next: null }
  }
}

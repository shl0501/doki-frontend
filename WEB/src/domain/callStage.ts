import { GIRLFRIEND_STAGE, STAGE_NAMES } from '../config/constants.ts'

/**
 * 통화를 걸기 전에 고르는 관계 단계. iOS `CallStage.swift` 대응.
 *
 * 서버는 단계마다 의상·장소가 통째로 다른 클립 세트를 한 벌씩 들고 있다
 * (`GET /call-clips?stage=N`, ADR-0015). 그래서 '어디서 만날까'는 곧 '어느 단계에서 만날까'다.
 * 별도의 장소 목록을 두지 않고 이 축 하나로 합쳤다.
 */
export interface CallStage {
  /** 서버 clip stage 축과 같은 값(1부터). */
  index: number
  name: string
  /** 아직 못 올라간 단계. 카드는 보여 주되 통화는 막는다. */
  isUnlocked: boolean
  /** 이미 넘긴 단계. 다시 고를 수 없다(iOS CallStage.isCleared). */
  isCleared: boolean
  /** 지금 도전(또는 여자친구면 만남)할 수 있는 단계. */
  isPlayable: boolean
}

export function stageBadge(stage: CallStage): string {
  return `STAGE ${stage.index}`
}

/** 바로 아래 단계 이름. 잠긴 이유를 설명할 때 쓴다. */
export function previousStageName(stage: CallStage): string | null {
  if (stage.index < 2 || stage.index - 2 >= STAGE_NAMES.length) return null
  return STAGE_NAMES[stage.index - 2]
}

/**
 * 이 캐릭터에게 보여 줄 단계 카드 전체. 잠긴 단계도 빠짐없이 낸다 —
 * 다음 단계가 눈에 걸쳐 있어야 '저기까지 가면 저런 게 나온다'가 보인다.
 *
 * `reachedStage` 는 **깬 단계 수**다. 첫 통화 전(0/null)이면 1단계가 도전
 * 가능하고, N단계를 깼으면 N단계까지 클리어 + N+1단계가 도전 가능해야 한다.
 */
export function allCallStages(reachedStage: number | null): CallStage[] {
  const clearedThrough = Math.min(Math.max(reachedStage ?? 0, 0), GIRLFRIEND_STAGE)
  const unlockedThrough = Math.min(clearedThrough + 1, GIRLFRIEND_STAGE)
  return STAGE_NAMES.map((name, offset) => {
    const index = offset + 1
    const isUnlocked = index <= unlockedThrough
    const isCleared = index <= clearedThrough
    return { index, name, isUnlocked, isCleared, isPlayable: isUnlocked && !isCleared }
  })
}

/** 들어왔을 때 가운데 놓일 카드 — 지금 도전할 수 있는 자리 (iOS startStage). */
export function startStage(stages: CallStage[]): CallStage | null {
  return (
    stages.find((stage) => stage.isPlayable) ??
    [...stages].reverse().find((stage) => stage.isUnlocked) ??
    stages[0] ??
    null
  )
}

/** 목록에서 보여줄 짧은 상태말 (RelationshipStage.shortLabel). */
export function stageShortLabel(stage: number | null): string {
  if (stage === null || stage <= 0) return '첫 대화 전'
  return STAGE_NAMES[Math.min(Math.max(stage - 1, 0), STAGE_NAMES.length - 1)]
}

export function isGirlfriendStage(stage: number | null): boolean {
  return stage === GIRLFRIEND_STAGE
}

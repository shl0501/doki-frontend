import type { CallStageOption, CharacterProfileDetail } from '../api/types.ts'
import type { CallStage } from './callStage.ts'

/**
 * 서버 스테이지 카탈로그 — iOS `CallStageCatalog.swift` 대응.
 *
 * `GET /characters/{id}` 의 `stages[]`(index/label/kind/unlocked)가 **유일한 원본**이다. 예전 웹은
 * 로컬 `STAGE_NAMES`(1..3) + 관계 단계로 카드를 만들었는데, 서버가 보너스 단계(4+)와 잠금을 직접
 * 내려주는 지금은 그 추측이 서버와 어긋난다. 못 받으면 **fail-closed** — 픽커·옷장·진입 전부 막는다.
 */
export type CallStageCatalogError =
  | { kind: 'emptyStages' }
  | { kind: 'duplicateIndex'; index: number }

export class CallStageCatalogValidationError extends Error {
  readonly reason: CallStageCatalogError

  constructor(reason: CallStageCatalogError) {
    super(reason.kind === 'emptyStages' ? 'EMPTY_STAGES' : `DUPLICATE_INDEX:${reason.index}`)
    this.name = 'CallStageCatalogValidationError'
    this.reason = reason
  }
}

export interface CallStageCatalog {
  stages: CallStage[]
  /** 지금 고를 수 있는 첫 단계 — 열려 있고 아직 안 깬 자리. */
  firstPlayable: CallStage | null
  /** `index` 다음으로 고를 수 있는 단계. 잠긴 단계는 건너뛴다. */
  nextPlayable: (index: number) => CallStage | null
  stage: (index: number) => CallStage | null
}

function isBonus(option: CallStageOption): boolean {
  return option.kind === 'bonus'
}

/**
 * `stages` 가 비었거나 index 가 중복이면 던진다. 정렬 뒤 `isCleared` 는 relationship 단계에만
 * 붙고(`index <= detail.stage`), `previousName` 은 relationship 이름만 이월된다 — 보너스는
 * "바로 아래 관계 단계" 설명에 끼어들지 않는다.
 */
export function buildCallStageCatalog(detail: Pick<CharacterProfileDetail, 'stage' | 'stages'>): CallStageCatalog {
  const options = detail.stages ?? []
  if (options.length === 0) throw new CallStageCatalogValidationError({ kind: 'emptyStages' })

  const seen = new Set<number>()
  for (const option of options) {
    if (seen.has(option.index)) {
      throw new CallStageCatalogValidationError({ kind: 'duplicateIndex', index: option.index })
    }
    seen.add(option.index)
  }

  const reached = detail.stage ?? 0
  let previousRelationshipName: string | null = null
  const stages: CallStage[] = [...options]
    .sort((a, b) => a.index - b.index)
    .map((option) => {
      const bonus = isBonus(option)
      const isUnlocked = option.unlocked ?? false
      const isCleared = !bonus && option.index <= reached
      const stage: CallStage = {
        index: option.index,
        name: option.label ?? `스테이지 ${option.index}`,
        isUnlocked,
        isCleared,
        isPlayable: isUnlocked && !isCleared,
        previousName: previousRelationshipName,
        isBonus: bonus,
      }
      if (!bonus) previousRelationshipName = stage.name
      return stage
    })

  return {
    stages,
    firstPlayable: stages.find((stage) => stage.isPlayable) ?? null,
    nextPlayable: (index) => stages.find((stage) => stage.index > index && stage.isPlayable) ?? null,
    stage: (index) => stages.find((stage) => stage.index === index) ?? null,
  }
}

import type { CallStageOption, CharacterProfileDetail } from '../api/types.ts'
import type { CallStage } from './callStage.ts'
import { STAGE_NAMES } from '../config/constants.ts'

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

/**
 * 관계 단계 사다리(프로필)에 찍을 이름표 — 서버 `stages[]` 중 relationship 만 index 순으로.
 * 라벨이 빈 칸은 로컬 `STAGE_NAMES` 로 채우고, 카탈로그가 아직 없거나 relationship 이 하나도 없으면
 * 통째로 로컬 1..3 이름표로 돈다(프로필이 늦게 와도 사다리가 비지 않게).
 */
export function relationshipStageLabels(
  options: readonly CallStageOption[] | null | undefined,
): { index: number; label: string }[] {
  const fallbackLabel = (index: number) => STAGE_NAMES[index - 1] ?? `스테이지 ${index}`
  const relationship = (options ?? [])
    .filter((option) => !isBonus(option))
    .sort((a, b) => a.index - b.index)
  if (relationship.length === 0) return STAGE_NAMES.map((label, offset) => ({ index: offset + 1, label }))
  return relationship.map((option) => ({
    index: option.index,
    label: option.label?.trim() || fallbackLabel(option.index),
  }))
}

/**
 * 통화 연결 화면에 깔 사진. iOS `CharacterProfileDetail.stagePhotoURL(stage:) ?? photoURL` 대응.
 *
 * **고른 단계의 사진**을 먼저 쓴다. 프로필 사진은 단계와 무관한 한 장이라 의상·장소가 다르다 —
 * 2·3단계 통화를 거는데 1단계 의상이 깔렸다가 통화 화면에서 바뀌면 "다른 단계가 번쩍였다"로
 * 보인다. 그 단계 사진이 없을 때만 프로필 사진으로 떨어진다(누구에게 거는지는 알아봐야 하니까).
 */
export function connectingPhotoUrl(
  detail: Pick<CharacterProfileDetail, 'stages' | 'profile_photo_url'>,
  stageIndex: number,
): string | null {
  const stagePhoto = detail.stages?.find((option) => option.index === stageIndex)?.photo_url
  return stagePhoto || detail.profile_photo_url || null
}

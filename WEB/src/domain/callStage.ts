import { STAGE_NAME_KEYS } from '../config/constants.ts'
import type { Translate } from '../i18n/locale.ts'
import { GIRLFRIEND_STAGE_FALLBACK } from './remoteConfigValues.ts'

/**
 * 통화를 걸기 전에 고르는 관계 단계. iOS `CallStage.swift` 대응.
 *
 * 서버는 단계마다 의상·장소가 통째로 다른 클립 세트를 한 벌씩 들고 있다
 * (`GET /call-clips?stage=N`, ADR-0015). 그래서 '어디서 만날까'는 곧 '어느 단계에서 만날까'다.
 * 별도의 장소 목록을 두지 않고 이 축 하나로 합쳤다.
 *
 * 목록은 **서버 카탈로그**(`domain/callStageCatalog.ts`)가 만든다. 예전의 로컬 1..3 생성
 * (`allCallStages`)은 서버가 보너스 단계와 잠금을 직접 내려주면서 사라졌다.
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
  /** 바로 아래 관계 단계 이름. 잠긴 이유를 설명할 때 쓴다(서버 카탈로그가 채운다). */
  previousName?: string | null
  /** 서버 kind === "bonus"(4+). 클리어 표시가 붙지 않는다. */
  isBonus?: boolean
}

export function stageBadge(stage: CallStage): string {
  return `STAGE ${stage.index}`
}

/**
 * 서버 카탈로그에 이름이 없을 때 화면에 쓸 단계 이름 — 관계 단계(1..3)는 로컬 이름표, 그 밖(보너스)은
 * "스테이지 N". 서버 이름은 번역하지 않으므로, 이 폴백만 `t` 를 거친다.
 */
export function fallbackStageName(index: number, t: Translate): string {
  const key = STAGE_NAME_KEYS[index - 1]
  return key ? t(key) : t('stage.badge', { n: index })
}

/** 화면에 그릴 단계 이름. 서버 이름이 있으면 그대로, 비었으면 폴백(`fallbackStageName`). */
export function stageDisplayName(stage: Pick<CallStage, 'index' | 'name'>, t: Translate): string {
  return stage.name || fallbackStageName(stage.index, t)
}

/** 바로 아래 관계 단계 이름(화면 문구). 서버 카탈로그 값이 있으면 그것, 없으면 로컬 이름표(폴백). */
export function previousStageName(stage: CallStage, t: Translate): string | null {
  if (stage.previousName !== undefined) return stage.previousName
  if (stage.index < 2 || stage.index - 2 >= STAGE_NAME_KEYS.length) return null
  return t(STAGE_NAME_KEYS[stage.index - 2])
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

/**
 * 목록에서 보여줄 짧은 상태말의 번역 키 (RelationshipStage.shortLabel).
 *
 * `hasTalked` 는 이미 대화를 나눈 상대인지다. 단계(stage)는 **넘긴** 단계만 올라가므로,
 * 통화를 4턴 하고 고백까지 실패한 상대도 stage 는 0 이다. 그 상태를 "첫 대화 전"이라
 * 부르면 사실과 다르다 — 목록의 "도전 중" 탭은 이미 그 상대를 세고 있다.
 */
export function stageShortLabel(stage: number | null, hasTalked = false): string {
  if (stage === null || stage <= 0) return hasTalked ? 'stage.inProgress' : 'stage.beforeFirstChat'
  return STAGE_NAME_KEYS[Math.min(Math.max(stage - 1, 0), STAGE_NAME_KEYS.length - 1)]
}

/** `stageShortLabel` 이 돌려줄 수 있는 번역 키 전부. */
export const STAGE_LABEL_KEYS: readonly string[] = [...STAGE_NAME_KEYS, 'stage.inProgress', 'stage.beforeFirstChat']

/** `girlfriendStage` 는 원격 설정 `game.girlfriend_stage`(폴백 3). */
export function isGirlfriendStage(stage: number | null, girlfriendStage: number = GIRLFRIEND_STAGE_FALLBACK): boolean {
  return stage === girlfriendStage
}

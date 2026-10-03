import type { CharacterProfileDetail, ProfileTmiItem } from '../api/types'

/** 프로필 카드 뒷면의 "기본 정보" 한 줄. `label` 은 번역 키(한국어)다. */
export interface ProfileFact {
  label: string
  value: string
}

export type ProfileCardSource = Pick<
  CharacterProfileDetail,
  | 'mbti' | 'height' | 'job' | 'hobby' | 'likes' | 'favorite_foods' | 'favorite_drink'
  | 'dislikes' | 'ideal_date' | 'everyday_habit' | 'tmi' | 'tmi_items'
>

const FACT_FIELDS: [string, keyof ProfileCardSource][] = [
  ['MBTI', 'mbti'],
  ['키', 'height'],
  ['직업', 'job'],
  ['취미', 'hobby'],
  ['좋아하는 것', 'likes'],
  ['좋아하는 음식', 'favorite_foods'],
  ['좋아하는 음료', 'favorite_drink'],
  ['싫어하는 것', 'dislikes'],
  ['데이트 취향', 'ideal_date'],
  ['생활 습관', 'everyday_habit'],
]

/** 값이 있는 항목만, 정해진 순서로. 서버가 안 준 칸은 줄 자체가 없다. */
export function profileFacts(detail: ProfileCardSource | null | undefined): ProfileFact[] {
  if (!detail) return []
  return FACT_FIELDS.flatMap(([label, key]) => {
    const value = detail[key]
    return typeof value === 'string' && value.trim() ? [{ label, value: value.trim() }] : []
  })
}

/**
 * 카드에 그릴 TMI 줄. 서버가 `tmi_items` 를 주면 그대로(잠긴 줄 포함), 없으면 예전
 * `tmi` 한 줄을 열린 줄로 쓴다.
 */
export function profileTmiItems(detail: ProfileCardSource | null | undefined): ProfileTmiItem[] {
  if (!detail) return []
  const items = (detail.tmi_items ?? []).filter((item) => item.locked || item.text?.trim())
  if (items.length > 0) return items
  const legacy = detail.tmi?.trim()
  return legacy ? [{ text: legacy, reveal_stage: 0, locked: false }] : []
}

import type { CallAction } from '../api/types.ts'
import type { ResolvedActionCategory } from './remoteConfigValues.ts'

/**
 * 행동 탭 id. 탭 목록·이름·설명·순서는 원격 설정 `action.categories` 가 원본이라 서버가 새 id 를
 * 더할 수 있다 — 그래서 열린 문자열이다. 아래 네 개는 내장 폴백 목록의 id 다.
 */
export type CallActionCategory = string
type BuiltInCategory = 'aegyo' | 'touch' | 'allure' | 'private'

export interface CallActionCategoryOption {
  id: CallActionCategory
  title: string
  description: string
}

/**
 * 원격 설정이 없을 때의 내장 목록 — iOS `CallActionCategory.allCases`와 순서까지 같은 네 구역.
 * 문구는 번역 키라 화면에서 `t()` 로 옮긴다(서버 목록은 이미 현재 언어로 풀려 온다).
 */
export const CALL_ACTION_CATEGORIES: readonly CallActionCategoryOption[] = [
  { id: 'aegyo', title: 'action.category.aegyo', description: 'action.category.aegyoDescription' },
  { id: 'touch', title: 'action.category.touch', description: 'action.category.touchDescription' },
  { id: 'allure', title: 'action.category.allure', description: 'action.category.allureDescription' },
  { id: 'private', title: 'action.category.private', description: 'action.category.privateDescription' },
]

/** 내장 목록의 번역 키 전부 — 커버리지 테스트가 펼친다. */
export const ACTION_CATEGORY_KEYS: readonly string[] = CALL_ACTION_CATEGORIES.flatMap((category) => [category.title, category.description])

const TOUCH_KEYS = new Set(['cheek_cup', 'cheek_poke', 'cheek_squish', 'double_cheek_poke'])
const ALLURE_KEYS = new Set([
  'groove_sway',
  'hair_flip',
  'hip_pop_pose',
  'hip_sway',
  'lip_touch_gaze',
  'over_shoulder_look',
  'shoulder_tease',
])

function aliasCategory(value: string): BuiltInCategory | null {
  switch (value) {
    case 'aegyo':
    case 'cute':
      return 'aegyo'
    case 'touch':
    case 'interaction':
    case 'interactive':
      return 'touch'
    case 'allure':
    case 'sexy':
    case 'flirt':
    case 'seductive':
      return 'allure'
    case 'private':
    case 'mature':
      return 'private'
    default:
      return null
  }
}

/** 서버 지정값 — 내장 별칭은 내장 id 로 모으고, 처음 보는 값은 그대로(서버 탭 목록에서 찾는다). */
function categoryFromServer(value: string | null | undefined): CallActionCategory | null {
  const normalized = value?.trim().toLowerCase()
  if (!normalized) return null
  return aliasCategory(normalized) ?? normalized
}

/**
 * 원본 clip_key 또는 `/calls/{clip_key}/...` URL을 같은 키로 정규화한다.
 * 2·3단계 CDN 경로의 `s2__`, `s3__` 접두사와 무드 접미사는 분류에 포함하지 않는다.
 */
export function callActionClipKey(action: Pick<CallAction, 'clip_key' | 'url'>): string {
  const explicit = action.clip_key?.trim()
  let key = explicit ?? ''
  if (!key) {
    const match = action.url.match(/\/calls\/([^/?#]+)/i)
    key = match?.[1] ?? ''
    try {
      key = decodeURIComponent(key)
    } catch {
      // 잘못 인코딩된 외부 URL이어도 빈 화면으로 만들지 않고 원문으로 분류한다.
    }
  }
  return key
    .toLowerCase()
    .replace(/^s\d+__/, '')
    .replace(/_(good|bad)$/, '')
}

/**
 * 서버 지정값(`action_category`)이 정본이고, 값이 아예 없는 구버전 응답만 클립 키로 추측한다(최후 폴백).
 * 돌려준 id 가 탭 목록에 없을 수 있다 — 화면은 `callActionTab` 으로 탭을 고른다.
 */
export function callActionCategory(
  action: Pick<CallAction, 'category' | 'action_category' | 'clip_key' | 'url'>,
): CallActionCategory {
  const serverCategory = categoryFromServer(action.action_category ?? action.category)
  if (serverCategory) return serverCategory

  const key = callActionClipKey(action)
  if (TOUCH_KEYS.has(key)) return 'touch'
  if (ALLURE_KEYS.has(key)) return 'allure'
  return 'aegyo'
}

/**
 * 행동이 들어갈 탭. 탭 목록에 없는 id(서버가 새로 만든 구역·오타)는 **첫 탭**에 둔다 — 행동이
 * 어느 탭에서도 안 보이는 일을 막는다.
 */
export function callActionTab(
  action: Pick<CallAction, 'category' | 'action_category' | 'clip_key' | 'url'>,
  tabIds: readonly string[],
): CallActionCategory {
  const id = callActionCategory(action)
  return tabIds.includes(id) ? id : (tabIds[0] ?? id)
}

/**
 * 화면에 그릴 탭 목록. 원격 설정(`action.categories`, 이미 현재 언어)이 있으면 그것, 없으면 내장 목록을
 * `translate` 로 옮겨 쓴다.
 */
export function callActionCategoryOptions(
  remote: readonly ResolvedActionCategory[] | null,
  translate: (key: string) => string,
): CallActionCategoryOption[] {
  if (remote && remote.length > 0) return remote.map((option) => ({ ...option }))
  return CALL_ACTION_CATEGORIES.map((option) => ({
    id: option.id,
    title: translate(option.title),
    description: translate(option.description),
  }))
}

import type { CallAction } from '../api/types.ts'

export type CallActionCategory = 'aegyo' | 'touch' | 'allure' | 'private'

export interface CallActionCategoryOption {
  id: CallActionCategory
  title: string
  description: string
}

/** iOS `CallActionCategory.allCases`와 순서까지 같은 네 구역. */
export const CALL_ACTION_CATEGORIES: readonly CallActionCategoryOption[] = [
  { id: 'aegyo', title: '애교', description: '가볍고 귀여운 반응을 볼 수 있어요.' },
  { id: 'touch', title: '터치', description: '화면 가까이 다가오는 상호작용이에요.' },
  { id: 'allure', title: '섹시', description: '분위기가 조금 더 가까워지는 순간이에요.' },
  { id: 'private', title: '프라이빗', description: '관계가 깊어지면 새로운 행동이 열려요.' },
]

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

function categoryFromServer(value: string | null | undefined): CallActionCategory | null {
  switch (value?.trim().toLowerCase()) {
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

/** 서버 지정값이 정본이고, 구버전 응답만 현재 클립 카탈로그로 폴백한다. */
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

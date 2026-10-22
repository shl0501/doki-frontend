import type { CallAction } from '../api/types.ts'

/**
 * 특별행동 잠금·가격(2026-10-21 계약 5–7).
 *
 *  - 여자친구 전: 모든 항목이 잠긴다. 시트는 구역 탭을 그대로 두고 구역마다 큰 자물쇠를 덮는다. 응답 최상위 `locked_reason == "girlfriend_required"`
 *    (항목마다 `lock_reason == "girlfriend_required"`, 구매는 403 GIRLFRIEND_REQUIRED).
 *  - 여자친구: 애교·상호작용·매력은 무료로 열린다(서버가 locked=false 로 준다).
 *    프라이빗은 1개당 `credit_price`(기본 10) — 기존 구매·소장 흐름 그대로.
 *
 * 무엇이 잠겼고 얼마인지는 서버가 정한다. 화면은 받은 값을 그대로 그린다.
 */

export const GIRLFRIEND_REQUIRED = 'girlfriend_required'
/** 구매 API 의 403 코드. */
export const GIRLFRIEND_REQUIRED_CODE = 'GIRLFRIEND_REQUIRED'

/** 구역마다 덮는 자물쇠 문구(i18n 키). */
export const GIRLFRIEND_SECTION_LOCK = 'action.girlfriendSectionLock'
/** 잠긴 항목을 눌렀을 때(구매 403 등) 안내 문구(i18n 키). */
export const GIRLFRIEND_LOCK_TITLE = 'action.girlfriendLockTitle'
export const GIRLFRIEND_LOCK_MESSAGE = 'action.girlfriendLockMessage'
/** 이 모듈의 화면 문구 키 전부 — 커버리지 테스트가 펼친다. */
export const ACTION_ACCESS_KEYS: readonly string[] = [GIRLFRIEND_SECTION_LOCK, GIRLFRIEND_LOCK_TITLE, GIRLFRIEND_LOCK_MESSAGE]

/**
 * 여자친구 전이라 시트가 잠겼는가(구역마다 자물쇠를 덮는다). 최상위 `locked_reason` 이 정본이고, 그 필드가 없는 응답이라도
 * 항목이 모두 `girlfriend_required` 로 잠겨 있으면 같은 뜻이다.
 */
export function isGirlfriendLockedSheet(
  lockedReason: string | null | undefined,
  actions: readonly Pick<CallAction, 'lock_reason'>[],
): boolean {
  if (lockedReason === GIRLFRIEND_REQUIRED) return true
  return actions.length > 0 && actions.every((action) => action.lock_reason === GIRLFRIEND_REQUIRED)
}

export type ActionBadge = { kind: 'price'; price: number } | { kind: 'free' } | { kind: 'owned' }

/**
 * 카드 구석의 표시. 사야 열리는 칸만 가격을, 산(프라이빗) 칸은 "소장"을, 나머지는 "무료".
 * 가격 0(웹 무료·해외 무료)은 무료다.
 */
export function actionBadge(
  action: Pick<CallAction, 'locked' | 'lock_reason' | 'credit_price' | 'owned'>,
  isPrivate: boolean,
): ActionBadge {
  const price = action.credit_price ?? 0
  if (action.locked) return price > 0 ? { kind: 'price', price } : { kind: 'free' }
  if (isPrivate && action.owned) return { kind: 'owned' }
  return { kind: 'free' }
}

/** 자물쇠를 달 칸인가 — 바로 열리는 무료 칸(가격 0 구매)에는 달지 않는다. */
export function showsActionLock(action: Pick<CallAction, 'locked' | 'lock_reason' | 'credit_price'>): boolean {
  if (!action.locked) return false
  return !(action.lock_reason === 'purchase_required' && (action.credit_price ?? 0) <= 0)
}

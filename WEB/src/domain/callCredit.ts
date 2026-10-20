/**
 * 통화 크레딧 규칙(2026-10-21 계약) — 서버 응답을 화면이 할 일로 바꾸는 순수 함수.
 *
 *  - 스테이지 도전은 새 통화를 만들 때 `price.call_credit_cost` 를 낸다. 모자라면 시작이 402.
 *  - 여자친구 통화는 1분씩 앞으로 산다(`billing.billed_until`). 화면은 그 5초 전에
 *    `POST /calls/{id}/tick` 을 불러 다음 1분을 사고, 실패하면 15초마다 다시 부른다.
 *  - tick·턴·첫 마디 중 하나라도 402 INSUFFICIENT_CREDIT 이면 "크레딧 소진" — 입력과 응답을 모두 막는다.
 *
 * 과금 여부는 서버가 정한다(웹 무료 규칙 포함). 화면은 서버가 준 값대로만 움직인다.
 * `ApiError`·`StreamError` 를 직접 들이지 않고 모양(code·payload)만 본다 — 도메인 테스트가 가볍게.
 */

export const INSUFFICIENT_CREDIT = 'INSUFFICIENT_CREDIT'

/** billed_until 몇 ms 전에 다음 1분을 사러 가는가. */
export const BILLING_TICK_LEAD_MS = 5_000
/** tick 이 실패(402 아님)했을 때 다시 부르는 간격. */
export const BILLING_TICK_RETRY_MS = 15_000

/** 원격 설정 키 — 여자친구 통화 1분 가격. 0 이면 차감 없음. */
export const GIRLFRIEND_PER_MINUTE_KEY = 'girlfriend_call_per_minute'

export interface CreditShortage {
  required: number | null
  available: number | null
}

interface ErrorLike {
  code?: unknown
  payload?: unknown
}

function numberOrNull(value: unknown): number | null {
  return typeof value === 'number' && Number.isFinite(value) ? value : null
}

/** 402 INSUFFICIENT_CREDIT 면 필요·보유 크레딧을, 아니면 null. */
export function creditShortageOf(error: unknown): CreditShortage | null {
  if (!error || typeof error !== 'object') return null
  const { code, payload } = error as ErrorLike
  if (code !== INSUFFICIENT_CREDIT) return null
  const detail = payload && typeof payload === 'object' ? (payload as Record<string, unknown>) : {}
  return { required: numberOrNull(detail.required), available: numberOrNull(detail.available) }
}

/** 여자친구 통화의 이용권 상태. `billedUntil` 은 epoch ms. */
export interface CallBilling {
  perMinute: number
  billedUntil: number | null
  billedMinutes: number
  /** tick 응답에만 온다. */
  creditBalance: number | null
}

function parseInstant(value: unknown): number | null {
  if (typeof value !== 'string' || value.length === 0) return null
  const ms = Date.parse(value)
  return Number.isFinite(ms) ? ms : null
}

/**
 * 통화 시작 응답의 `billing` 또는 tick 응답 → CallBilling. 여자친구 통화가 아니면(null·깨진 값) null.
 * 숫자가 아닌 per_minute 는 0(과금 없음)으로 본다.
 */
export function parseCallBilling(raw: unknown): CallBilling | null {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return null
  const source = raw as Record<string, unknown>
  const perMinute = numberOrNull(source.per_minute)
  return {
    perMinute: perMinute !== null && perMinute > 0 ? perMinute : 0,
    billedUntil: parseInstant(source.billed_until),
    billedMinutes: numberOrNull(source.billed_minutes) ?? 0,
    creditBalance: numberOrNull(source.credit_balance),
  }
}

/** 이 통화를 분 단위로 사야 하는가 — 가격이 있고 이용권 끝이 있다. */
export function isMeteredBilling(billing: CallBilling | null): billing is CallBilling & { billedUntil: number } {
  return billing !== null && billing.perMinute > 0 && billing.billedUntil !== null
}

/**
 * 다음 tick 까지 기다릴 ms. 과금하지 않는 통화면 null(예약하지 않는다).
 * 이미 lead 안쪽이거나 지났으면 0 — 바로 부른다.
 */
export function nextTickDelay(billing: CallBilling | null, now: number, leadMs = BILLING_TICK_LEAD_MS): number | null {
  if (!isMeteredBilling(billing)) return null
  return Math.max(0, billing.billedUntil - leadMs - now)
}

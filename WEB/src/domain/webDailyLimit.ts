/**
 * 웹 무료 개방(2026-10-07)의 서버 응답 코드를 화면이 할 일로 바꾼다.
 *
 * 웹에서는 사진·특별행동(비공개 구역 제외)을 무료로 열고 대신 하루 횟수를 서버가 센다.
 * 텍스트 채팅은 영상통화 밖에서 막힌다. 횟수와 막힘은 **재시도로 풀리지 않는다** — 다시
 * 보내면 같은 응답이 올 뿐이라, 스트림 러너도 이 코드들은 재시도·폴백 없이 그대로 넘긴다.
 *
 * `ApiError`·`StreamError` 를 직접 들이지 않고 모양(status·code·payload)만 본다 — 도메인
 * 테스트가 네트워크 계층까지 끌고 오지 않게(paidContent 와 같은 방식).
 */

/** 429 — 오늘 무료로 열 수 있는 횟수를 다 썼다. `kind` 는 'photo' | 'special_clip'. */
export const DAILY_FREE_UNLOCK_LIMIT_REACHED = 'DAILY_FREE_UNLOCK_LIMIT_REACHED'
/** 429 — 오늘 통화에서 나눌 수 있는 대화를 다 썼다. */
export const DAILY_REPLY_LIMIT_REACHED = 'DAILY_REPLY_LIMIT_REACHED'
/** 403 — 웹은 영상통화 밖의 텍스트 채팅을 받지 않는다(여자친구여도). */
export const TEXT_CHAT_DISABLED = 'TEXT_CHAT_DISABLED'

/** 화면 문구(i18n 키). 번역은 locale*.ts 에 있다. */
export const DAILY_FREE_UNLOCK_LIMIT_TITLE = 'error.dailyLimitTitle'
export const DAILY_FREE_UNLOCK_LIMIT_MESSAGE = 'error.dailyFreeUnlockLimit'
export const DAILY_REPLY_LIMIT_MESSAGE = 'error.dailyReplyLimit'
export const TEXT_CHAT_DISABLED_MESSAGE = 'error.textChatDisabled'

export type WebLimit =
  | { kind: 'freeUnlock'; target: 'photo' | 'special_clip' | null; limit: number | null; used: number | null }
  | { kind: 'reply'; limit: number | null; used: number | null }
  | { kind: 'textChatDisabled' }

interface ErrorLike {
  status?: unknown
  code?: unknown
  payload?: unknown
}

function numberOrNull(value: unknown): number | null {
  return typeof value === 'number' && Number.isFinite(value) ? value : null
}

/** 서버 오류가 웹 무료 개방의 한도·막힘이면 그 내용을, 아니면 null. */
export function webLimitOf(error: unknown): WebLimit | null {
  if (!error || typeof error !== 'object') return null
  const { code, payload } = error as ErrorLike
  if (typeof code !== 'string') return null
  const detail = payload && typeof payload === 'object' ? (payload as Record<string, unknown>) : {}
  switch (code) {
    case DAILY_FREE_UNLOCK_LIMIT_REACHED: {
      const target = detail.kind === 'photo' || detail.kind === 'special_clip' ? detail.kind : null
      return { kind: 'freeUnlock', target, limit: numberOrNull(detail.limit), used: numberOrNull(detail.used) }
    }
    case DAILY_REPLY_LIMIT_REACHED:
      return { kind: 'reply', limit: numberOrNull(detail.limit), used: numberOrNull(detail.used) }
    case TEXT_CHAT_DISABLED:
      return { kind: 'textChatDisabled' }
    default:
      return null
  }
}

/**
 * 다시 보내도 같은 답이 올 대화 실패인가. 스트림 러너는 이 코드를 재시도하지 않고,
 * 화면은 예전(비스트리밍) 경로로 내려가지 않는다 — 내려가면 같은 한도에 한 번 더 부딪힌다.
 */
export function isFinalTurnRefusal(code: string | null | undefined): boolean {
  // 크레딧 소진(402 INSUFFICIENT_CREDIT, 여자친구 통화의 분 단위 과금)도 충전 전에는 같은 답이다.
  return code === DAILY_REPLY_LIMIT_REACHED || code === TEXT_CHAT_DISABLED || code === 'INSUFFICIENT_CREDIT'
}

/** 무료(가격 0)로 열 수 있는가. 가격을 모르면(null) 무료로 치지 않는다. */
export function isFreeUnlock(price: number | null | undefined): boolean {
  return price === 0
}

/** 이 모듈의 화면 문구 키 전부 — 커버리지 테스트가 펼친다. */
export const WEB_LIMIT_KEYS: readonly string[] = [
  DAILY_FREE_UNLOCK_LIMIT_TITLE,
  DAILY_FREE_UNLOCK_LIMIT_MESSAGE,
  DAILY_REPLY_LIMIT_MESSAGE,
  TEXT_CHAT_DISABLED_MESSAGE,
]

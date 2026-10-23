/**
 * 스테이지 클리어 뒤 앱 안 피드백(2026-10-23). 별점 1~5·한 줄 의견을 받고, 처음 낸 회원에게 한 번
 * 무상 크레딧을 준다(얼마인지는 서버 `promo.feedback.reward`).
 *
 * 스토어 리뷰와 엮지 않는다 — 스토어 리뷰 보상은 Google Play·App Store 정책 위반이다. 웹은 스토어가
 * 없어 리뷰 창도 띄우지 않는다.
 *
 * 묻는 횟수(2026-10-24, api-svc 152): 그냥 닫으면 서버에 알리고(`/feedback/dismiss`), 서버가 며칠 뒤
 * 다시·최대 세 번까지만 `ask` 를 true 로 준다. 냈으면 끝.
 */

export interface FeedbackStatus {
  reward: number
  /** 서버의 `ask`. 152 전 서버는 안 주므로 그땐 켜져 있고 아직 안 냈을 때. */
  shouldAsk: boolean
}

export interface FeedbackClaim {
  granted: number
  already: boolean
}

function record(raw: unknown): Record<string, unknown> | null {
  return raw !== null && typeof raw === 'object' && !Array.isArray(raw) ? (raw as Record<string, unknown>) : null
}

function count(value: unknown): number {
  return typeof value === 'number' && Number.isFinite(value) ? Math.max(0, Math.trunc(value)) : 0
}

/** 모양이 틀리면 null — 묻지 않는다. */
export function parseFeedbackStatus(raw: unknown): FeedbackStatus | null {
  const row = record(raw)
  if (!row || typeof row.enabled !== 'boolean') return null
  const ask = typeof row.ask === 'boolean' ? row.ask : row.enabled && row.submitted !== true
  return { reward: count(row.reward), shouldAsk: ask }
}

export function parseFeedbackClaim(raw: unknown): FeedbackClaim | null {
  const row = record(raw)
  if (!row || (!('granted' in row) && !('already' in row))) return null
  return { granted: count(row.granted), already: row.already === true }
}

export function feedbackBody(rating: number, comment: string, locale: string) {
  const text = comment.trim().slice(0, 1000)
  return {
    rating: Math.min(5, Math.max(1, Math.trunc(rating))),
    comment: text.length > 0 ? text : null,
    platform: 'web' as const,
    locale,
  }
}

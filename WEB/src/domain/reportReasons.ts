/**
 * 신고 사유 목록 — iOS `ModerationAPI.ReportReason` 대응.
 *
 * 서버 설정(`moderation.report_reasons`, JSON 배열)이 원본이고, 못 받았거나 비었으면 내장 목록으로 떨어진다.
 * 순수 함수라 원격 설정 문자열을 인자로 받는다.
 */

import type { Translate } from '../i18n/locale.ts'

export interface ReportReason {
  id: string
  /** 서버 목록이면 서버 문구 그대로, 내장 목록이면 번역 키. 화면은 `reportReasonTitle` 로 그린다. */
  title: string
}

export const BUILTIN_REPORT_REASONS: readonly ReportReason[] = [
  { id: 'sexual', title: 'report.reason.sexual' },
  { id: 'violence', title: 'report.reason.violence' },
  { id: 'illegal', title: 'report.reason.illegal' },
  { id: 'privacy', title: 'report.reason.privacy' },
  { id: 'other', title: 'report.reason.other' },
]

/** 내장 목록의 번역 키 — 커버리지 테스트가 펼친다. */
export const REPORT_REASON_KEYS: readonly string[] = BUILTIN_REPORT_REASONS.map((reason) => reason.title)

/** 화면에 그릴 사유 이름. 서버 문구는 번역하지 않고, 내장 목록만 `t` 를 거친다. */
export function reportReasonTitle(reason: ReportReason, t: Translate): string {
  return REPORT_REASON_KEYS.includes(reason.title) ? t(reason.title) : reason.title
}

export function parseReportReasons(raw: string): ReportReason[] {
  if (!raw) return [...BUILTIN_REPORT_REASONS]
  try {
    const parsed = JSON.parse(raw) as unknown
    if (!Array.isArray(parsed)) return [...BUILTIN_REPORT_REASONS]
    const reasons = parsed.filter(
      (item): item is ReportReason =>
        !!item &&
        typeof item === 'object' &&
        typeof (item as ReportReason).id === 'string' &&
        typeof (item as ReportReason).title === 'string',
    )
    return reasons.length > 0 ? reasons : [...BUILTIN_REPORT_REASONS]
  } catch {
    return [...BUILTIN_REPORT_REASONS]
  }
}

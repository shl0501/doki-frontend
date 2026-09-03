/**
 * 신고 사유 목록 — iOS `ModerationAPI.ReportReason` 대응.
 *
 * 서버 설정(`moderation.report_reasons`, JSON 배열)이 원본이고, 못 받았거나 비었으면 내장 목록으로 떨어진다.
 * 순수 함수라 원격 설정 문자열을 인자로 받는다.
 */

export interface ReportReason {
  id: string
  title: string
}

export const BUILTIN_REPORT_REASONS: readonly ReportReason[] = [
  { id: 'sexual', title: '음란성 또는 선정적인 내용' },
  { id: 'violence', title: '폭력적이거나 혐오스러운 내용' },
  { id: 'illegal', title: '불법 정보 또는 위험한 내용' },
  { id: 'privacy', title: '개인정보 또는 권리 침해' },
  { id: 'other', title: '기타' },
]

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

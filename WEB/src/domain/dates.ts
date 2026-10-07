/**
 * 날짜 다루기. 서버는 마이크로초 ISO8601 을 준다 — JS `new Date()` 가 그대로 먹는다.
 * (iOS 는 `DateDecoding.flexibleISO8601` 로 같은 일을 한다.)
 */

export function parseDate(raw: string | null | undefined): Date | null {
  if (!raw) return null
  const date = new Date(raw)
  return Number.isNaN(date.getTime()) ? null : date
}

/** 최신이 앞. 시각이 없는 항목은 뒤로 보낸다 — 앞에 두면 최신인 척 맨 위를 차지한다. */
export function compareByRecency(a: Date | null, b: Date | null): number {
  if (a && b) return b.getTime() - a.getTime()
  if (a) return -1
  if (b) return 1
  return 0
}

/**
 * 대화 목록의 시각 표기 (iOS `ConversationRow.displayTime`).
 * 오늘이면 "오후 3:04", 아니면 "3월 8일".
 */
export function conversationTimeLabel(raw: string | null | undefined, locale = 'ko-KR'): string {
  const date = parseDate(raw)
  if (!date) return ''

  const now = new Date()
  const isToday =
    date.getFullYear() === now.getFullYear() &&
    date.getMonth() === now.getMonth() &&
    date.getDate() === now.getDate()

  // 한국어가 아닌 화면은 그 언어의 시각·날짜 표기를 쓴다("3:04 PM", "Mar 8").
  if (locale !== 'ko-KR') {
    return isToday
      ? new Intl.DateTimeFormat(locale, { hour: 'numeric', minute: '2-digit' }).format(date)
      : new Intl.DateTimeFormat(locale, { month: 'short', day: 'numeric' }).format(date)
  }
  if (isToday) {
    const hours = date.getHours()
    const period = hours < 12 ? '오전' : '오후'
    const display = hours % 12 === 0 ? 12 : hours % 12
    return `${period} ${display}:${String(date.getMinutes()).padStart(2, '0')}`
  }
  return `${date.getMonth() + 1}월 ${date.getDate()}일`
}

/** "오전 7:00" (iOS `MorningCallSchedule.label`). 24시간 표기는 모닝콜 말맛과 어긋난다. */
export function timeOfDayLabel(hour: number, minute: number): string {
  const period = hour < 12 ? '오전' : '오후'
  const display = hour % 12 === 0 ? 12 : hour % 12
  return `${period} ${display}:${String(minute).padStart(2, '0')}`
}

/**
 * MY 탭 출석 보상(2026-10-21 계약 "추가 2"). 하루 1회(KST 0시 경계) 무상 크레딧, 7일 주기
 * 보상 [10,10,20,20,30,30,50], 연속이 끊기면 1일차. 무엇을 얼마 주는지는 서버가 정한다.
 *
 * 화면은 GET 이 `enabled: true` 로 올 때만 카드를 그린다 — 꺼졌거나 못 읽으면 숨긴다.
 */

export const ATTENDANCE_DAYS = 7

export interface AttendanceState {
  rewards: number[]
  checkedToday: boolean
  /** 오늘이 몇 일차인가(1~7). 출석했으면 오늘 받은 칸. */
  todayDay: number
  todayReward: number
  streak: number
  creditBalance: number | null
}

export interface AttendanceClaim {
  granted: number
  day: number
  streak: number
  already: boolean
  creditBalance: number | null
}

export type AttendanceCellStatus = 'done' | 'today' | 'upcoming'

export interface AttendanceCell {
  day: number
  reward: number
  status: AttendanceCellStatus
}

function intOrNull(value: unknown): number | null {
  return typeof value === 'number' && Number.isFinite(value) ? Math.trunc(value) : null
}

function record(raw: unknown): Record<string, unknown> | null {
  return raw && typeof raw === 'object' && !Array.isArray(raw) ? (raw as Record<string, unknown>) : null
}

/** GET 응답 → 카드 상태. 꺼졌거나(`enabled` 가 true 가 아님) 모양이 깨졌으면 null — 카드를 숨긴다. */
export function parseAttendance(raw: unknown): AttendanceState | null {
  const source = record(raw)
  if (!source || source.enabled !== true) return null
  const rewards = Array.isArray(source.rewards)
    ? source.rewards.map(intOrNull).filter((value): value is number => value !== null && value >= 0)
    : []
  if (rewards.length === 0) return null
  const todayDay = intOrNull(source.today_day)
  if (todayDay === null || todayDay < 1 || todayDay > rewards.length) return null
  return {
    rewards,
    checkedToday: source.checked_today === true,
    todayDay,
    todayReward: intOrNull(source.today_reward) ?? rewards[todayDay - 1],
    streak: Math.max(0, intOrNull(source.streak) ?? 0),
    creditBalance: intOrNull(source.credit_balance),
  }
}

/** POST 응답 → 받은 결과. 모양이 깨졌으면 null. 같은 날 두 번째는 already=true, granted=0. */
export function parseAttendanceClaim(raw: unknown): AttendanceClaim | null {
  const source = record(raw)
  if (!source) return null
  const granted = intOrNull(source.granted)
  const day = intOrNull(source.day)
  if (granted === null || day === null) return null
  return {
    granted: Math.max(0, granted),
    day,
    streak: Math.max(0, intOrNull(source.streak) ?? 0),
    already: source.already === true,
    creditBalance: intOrNull(source.credit_balance),
  }
}

/** 받은 뒤의 카드 상태 — 다시 부르지 않고 오늘 칸을 받은 것으로 바꾼다. */
export function applyAttendanceClaim(state: AttendanceState, claim: AttendanceClaim): AttendanceState {
  const day = claim.day >= 1 && claim.day <= state.rewards.length ? claim.day : state.todayDay
  return {
    ...state,
    checkedToday: true,
    todayDay: day,
    todayReward: claim.already ? state.todayReward : claim.granted,
    streak: claim.streak,
    creditBalance: claim.creditBalance ?? state.creditBalance,
  }
}

/**
 * 7칸. 이번 주기에서 오늘 앞의 칸은 받은 칸, 오늘 칸은 출석했으면 받은 칸·아니면 강조, 뒤는 남은 칸.
 */
export function attendanceCells(state: AttendanceState): AttendanceCell[] {
  return state.rewards.map((reward, index) => {
    const day = index + 1
    let status: AttendanceCellStatus = 'upcoming'
    if (day < state.todayDay || (day === state.todayDay && state.checkedToday)) status = 'done'
    else if (day === state.todayDay) status = 'today'
    return { day, reward, status }
  })
}

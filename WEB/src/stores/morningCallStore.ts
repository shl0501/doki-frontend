import { create } from 'zustand'
import {
  MORNING_CALL_DEFAULT_HOUR,
  MORNING_CALL_DEFAULT_MINUTE,
  MORNING_CALL_PAYMENTS_ENABLED,
} from '../config/constants'
import { formatNumber } from '../domain/korean'
import { timeOfDayLabel } from '../domain/dates'
import { pricing, remoteConfig } from './remoteConfigStore'

/**
 * 캐릭터별 모닝콜 구독. iOS `MorningCallStore` 대응.
 *
 * 서버에 구독 API 가 아직 없어 브라우저에 저장한다.
 * `POST /api/v1/characters/{id}/morning-call` 이 생기면 아래 persist/삭제만 그 호출로
 * 바꾸면 화면은 그대로 쓴다.
 *
 * **웹에는 알림이 없다.** iOS 는 `MorningCallNotifier` 로 로컬 알림을 예약하지만,
 * 브라우저는 앱이 닫혀 있으면 아침에 아무 일도 일어나지 않는다. 그래서 화면이 이 사실을
 * 명시한다(예약된 척하지 않는다).
 */
export interface MorningCallSchedule {
  hour: number
  minute: number
}

const STORAGE_KEY = 'morningCall.schedules'

/**
 * 기본 기상 시각(iOS MorningCall.defaultSchedule). 처음 켜는 사람에게 시각부터 고르게 하면 그 자리에서
 * 이탈한다. 흔한 값을 서버 설정(game.morning_call_default_hour)에서 받아 미리 넣어 둔다.
 */
export function defaultSchedule(): MorningCallSchedule {
  return {
    hour: remoteConfig.int('game.morning_call_default_hour', MORNING_CALL_DEFAULT_HOUR),
    minute: MORNING_CALL_DEFAULT_MINUTE,
  }
}

function readStored(): Record<string, MorningCallSchedule> {
  try {
    const raw = window.localStorage.getItem(STORAGE_KEY)
    if (!raw) return {}
    const parsed = JSON.parse(raw) as unknown
    if (!parsed || typeof parsed !== 'object') return {}
    return parsed as Record<string, MorningCallSchedule>
  } catch {
    return {}
  }
}

function persist(schedules: Record<string, MorningCallSchedule>): void {
  try {
    window.localStorage.setItem(STORAGE_KEY, JSON.stringify(schedules))
  } catch {
    /* 저장 실패는 세션 안에서만 유지된다 */
  }
}

interface MorningCallState {
  schedules: Record<string, MorningCallSchedule>
  subscribe: (characterId: string, schedule?: MorningCallSchedule) => void
  unsubscribe: (characterId: string) => void
  setSchedule: (characterId: string, schedule: MorningCallSchedule) => void
  /**
   * 여자친구였다가 아닌 상태로 내려간 캐릭터의 구독은 남겨 두지 않는다.
   * 그대로 두면 목록에 안 보이면서 청구액만 오르는, 설명할 수 없는 상태가 된다.
   */
  prune: (eligibleIds: Set<string>) => void
}

export const useMorningCallStore = create<MorningCallState>((set, get) => ({
  schedules: readStored(),

  subscribe: (characterId, schedule = defaultSchedule()) => {
    const next = { ...get().schedules, [characterId]: schedule }
    persist(next)
    set({ schedules: next })
  },

  unsubscribe: (characterId) => {
    const next = { ...get().schedules }
    delete next[characterId]
    persist(next)
    set({ schedules: next })
  },

  setSchedule: (characterId, schedule) => {
    // 구독 중일 때만 시각을 옮긴다. 꺼 둔 캐릭터의 시각을 붙들고 있어 봐야 쓸 데가 없다.
    if (!get().schedules[characterId]) return
    const next = { ...get().schedules, [characterId]: schedule }
    persist(next)
    set({ schedules: next })
  },

  prune: (eligibleIds) => {
    const current = get().schedules
    const stale = Object.keys(current).filter((id) => !eligibleIds.has(id))
    if (stale.length === 0) return
    const next = { ...current }
    for (const id of stale) delete next[id]
    persist(next)
    set({ schedules: next })
  },
}))

/* ---------------------------- 표시용 ---------------------------- */

export function scheduleLabel(schedule: MorningCallSchedule): string {
  return timeOfDayLabel(schedule.hour, schedule.minute)
}

/** 캐릭터 한 명당 월 구독료(원). 서버 app_config(price.morning_call_monthly)가 원본이다 — 없으면 0. */
export function morningCallMonthlyPrice(): number {
  return pricing.value('morning_call_monthly')
}

/** 결제가 없는 동안은 값을 붙이지 않는다 — 결제로 이어지지 않는 가격은 "동작하지 않는 기능"이다(iOS 6f45573). */
export function morningCallPriceLabel(): string {
  if (!MORNING_CALL_PAYMENTS_ENABLED) return '무료'
  return `월 ${formatNumber(morningCallMonthlyPrice())}원`
}

/** 여러 명을 구독했을 때 이번 달 청구액. */
export function morningCallTotalLabel(count: number): string {
  if (!MORNING_CALL_PAYMENTS_ENABLED) return '무료'
  return `월 ${formatNumber(morningCallMonthlyPrice() * count)}원`
}

/** "07:00" 문자열 <-> 스케줄. `<input type="time">` 이 이 형태를 쓴다. */
export function scheduleToInputValue(schedule: MorningCallSchedule): string {
  return `${String(schedule.hour).padStart(2, '0')}:${String(schedule.minute).padStart(2, '0')}`
}

export function scheduleFromInputValue(value: string): MorningCallSchedule {
  const [hour, minute] = value.split(':').map((part) => Number.parseInt(part, 10))
  if (Number.isNaN(hour) || Number.isNaN(minute)) return defaultSchedule()
  return { hour, minute }
}

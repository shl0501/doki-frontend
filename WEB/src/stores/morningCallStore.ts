import { create } from 'zustand'
import {
  MORNING_CALL_DEFAULT_HOUR,
  MORNING_CALL_DEFAULT_MINUTE,
  MORNING_CALL_PAYMENTS_ENABLED,
} from '../config/constants'
import { formatNumber } from '../domain/korean'
import { timeOfDayLabel } from '../domain/dates'
import type { Translate } from '../i18n/locale'
import { pricing, remoteConfig } from './remoteConfigStore'

import { morningCallApi } from '../api/morningCallApi'
import { tokenStore } from '../api/tokenStore'

/** 회원별 서버 예약. 웹에서는 예약을 관리하고 알림은 로그인된 앱에서 받는다. */
export interface MorningCallSchedule {
  hour: number
  minute: number
}

let generation = 0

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

interface MorningCallState {
  schedules: Record<string, MorningCallSchedule>
  owner: number | null
  loading: boolean
  saving: boolean
  /** 번역 키. */
  error: string | null
  reset: () => void
  refresh: () => Promise<void>
  subscribe: (characterId: string, schedule?: MorningCallSchedule) => Promise<boolean>
  unsubscribe: (characterId: string) => Promise<boolean>
  setSchedule: (characterId: string, schedule: MorningCallSchedule) => Promise<boolean>
}

export const useMorningCallStore = create<MorningCallState>((set, get) => {
  const mutate = async (id: string, schedule: MorningCallSchedule | null): Promise<boolean> => {
    const owner = tokenStore.member?.id
    if (!owner || tokenStore.isGuest || get().saving || get().loading) return false
    if (get().owner !== owner) get().reset()
    const current = ++generation
    set({ saving: true, error: null, owner })
    try {
      const saved = schedule ? await morningCallApi.save(id, schedule.hour, schedule.minute) : (await morningCallApi.remove(id), null)
      if (current !== generation || tokenStore.member?.id !== owner || tokenStore.isGuest) return false
      const schedules = { ...get().schedules }
      if (saved) schedules[id] = { hour: saved.hour, minute: saved.minute }
      else delete schedules[id]
      set({ schedules })
      return true
    } catch {
      if (current === generation) set({ error: 'morningCall.saveFailed' })
      return false
    } finally {
      if (current === generation) set({ saving: false })
    }
  }
  return {
    schedules: {}, owner: null, loading: false, saving: false, error: null,
    reset: () => { generation++; set({ schedules: {}, owner: null, loading: false, saving: false, error: null }) },
    refresh: async () => {
      const owner = tokenStore.isGuest ? null : tokenStore.member?.id ?? null
      if (get().owner !== owner) get().reset()
      if (!owner || get().loading || get().saving) return
      const current = ++generation
      set({ owner, loading: true, error: null })
      try {
        const response = await morningCallApi.list()
        if (current !== generation || tokenStore.member?.id !== owner || tokenStore.isGuest) return
        set({ schedules: Object.fromEntries(response.schedules.filter(row => row.enabled).map(row => [String(row.character_id), { hour: row.hour, minute: row.minute }])) })
      } catch {
        if (current === generation) set({ error: 'morningCall.loadFailed' })
      } finally {
        if (current === generation) set({ loading: false })
      }
    },
    subscribe: (id, schedule = defaultSchedule()) => mutate(id, schedule),
    unsubscribe: id => mutate(id, null),
    setSchedule: (id, schedule) => get().schedules[id] ? mutate(id, schedule) : Promise.resolve(false),
  }
})

/* ---------------------------- 표시용 ---------------------------- */

export function scheduleLabel(schedule: MorningCallSchedule): string {
  return timeOfDayLabel(schedule.hour, schedule.minute)
}

/** 캐릭터 한 명당 월 구독료(원). 서버 app_config(price.morning_call_monthly)가 원본이다 — 없으면 0. */
export function morningCallMonthlyPrice(): number {
  return pricing.value('morning_call_monthly')
}

/** 결제가 없는 동안은 값을 붙이지 않는다 — 결제로 이어지지 않는 가격은 "동작하지 않는 기능"이다(iOS 6f45573). */
export function morningCallPriceLabel(t: Translate): string {
  if (!MORNING_CALL_PAYMENTS_ENABLED) return t('common.free')
  return t('morningCall.monthlyPrice', { price: formatNumber(morningCallMonthlyPrice()) })
}

/** 여러 명을 구독했을 때 이번 달 청구액. */
export function morningCallTotalLabel(count: number, t: Translate): string {
  if (!MORNING_CALL_PAYMENTS_ENABLED) return t('common.free')
  return t('morningCall.monthlyPrice', { price: formatNumber(morningCallMonthlyPrice() * count) })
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

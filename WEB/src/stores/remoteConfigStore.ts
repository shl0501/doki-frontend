import { useMemo } from 'react'
import { create } from 'zustand'
import { systemApi } from '../api/systemApi'
import { GUEST_SHORTS_LIMIT_FALLBACK } from '../domain/guestGates'
import { creditPolicyCopy, type CreditPolicyCopy } from '../domain/creditPolicyCopy'
import { translate, type AppLocale } from '../i18n/locale'
import { CALL_VIDEO_RATE } from '../config/constants'
import {
  CALL_VIDEO_RATE_KEY,
  CREDIT_EXPIRE_MONTHS_FALLBACK,
  SELF_CANCEL_DAYS_FALLBACK,
  parseActionCategories,
  parseExplorePreferredOrder,
  parseGirlfriendStage,
  resolveCallVideoRate,
  type ResolvedActionCategory,
} from '../domain/remoteConfigValues'

/**
 * 서버 app_config 전체를 들고 있는 운영 설정 저장소 — iOS `RemoteConfig.swift` + `PricingConfig.swift` 대응.
 *
 * 가격(price.*)·게임 규칙(game.*)·문구(copy.*)·앱 정책(app.* 및 web.*)처럼 **심사 없이 바꿔야 하는 값**이
 * 전부 여기로 들어온다. 앱 시작 시 한 번 받아 localStorage 에 캐시하므로, 서버에 못 닿아도
 * 마지막 값으로 돈다. 모듈 로드 시 동기로 하이드레이트해서(iOS static initializer) 첫 렌더부터
 * 마지막 값이 보인다.
 *
 * 훅 밖(도메인 게터·이벤트 핸들러)에서도 읽어야 하므로 `remoteConfig`/`pricing` 접근자를 따로 둔다.
 */

const CACHE_KEY = 'dokilabs.remoteConfig'

function readCache(): Record<string, string> {
  try {
    const raw = window.localStorage.getItem(CACHE_KEY)
    if (!raw) return {}
    const parsed = JSON.parse(raw) as unknown
    if (!parsed || typeof parsed !== 'object') return {}
    const out: Record<string, string> = {}
    for (const [key, value] of Object.entries(parsed as Record<string, unknown>)) {
      if (typeof value === 'string') out[key] = value
    }
    return out
  } catch {
    return {}
  }
}

function writeCache(values: Record<string, string>): void {
  try {
    window.localStorage.setItem(CACHE_KEY, JSON.stringify(values))
  } catch {
    /* 프라이빗 모드 — 이번 세션 동안은 메모리 값으로 돈다 */
  }
}

interface RemoteConfigState {
  values: Record<string, string>
  /** 서버에서 한 번 받아 온다. 빈 응답(서버 없음·실패)이면 기존 값을 유지한다. */
  refresh: () => Promise<void>
}

export const useRemoteConfigStore = create<RemoteConfigState>((set) => ({
  values: readCache(),

  refresh: async () => {
    const config = await systemApi.config()
    if (Object.keys(config).length === 0) return
    writeCache(config)
    set({ values: config })
  },
}))

/** 훅 밖 접근자. 게임 규칙처럼 0 이 말이 안 되는 값은 fallback 을 넣어 부른다. */
export const remoteConfig = {
  int(key: string, fallback = 0): number {
    const raw = useRemoteConfigStore.getState().values[key]
    if (raw === undefined) return fallback
    const value = Number.parseInt(raw, 10)
    return Number.isFinite(value) ? value : fallback
  },
  string(key: string, fallback = ''): string {
    const value = useRemoteConfigStore.getState().values[key] ?? ''
    return value.length === 0 ? fallback : value
  },
  /** 여자친구 단계 번호 (`game.girlfriend_stage`, 폴백 3). 훅 밖(통화 진입·채팅 잠금 판정)용. */
  girlfriendStage(): number {
    return parseGirlfriendStage(useRemoteConfigStore.getState().values['game.girlfriend_stage'])
  },
  /** 탐색 노출 순서 (`explore.preferred_order`, 폴백 [2,5,8]). 목록을 받는 순간 한 번 정렬할 때. */
  explorePreferredOrder(): number[] {
    return parseExplorePreferredOrder(useRemoteConfigStore.getState().values['explore.preferred_order'])
  },
  /** 이 캐릭터·단계의 통화 영상 배속 (`call.video_rate`, 폴백 CALL_VIDEO_RATE). 오버레이를 트는 순간 읽는다. */
  callVideoRate(characterId: number, stage?: number | null): number {
    return resolveCallVideoRate(useRemoteConfigStore.getState().values[CALL_VIDEO_RATE_KEY], characterId, stage, CALL_VIDEO_RATE)
  },
}

/**
 * 크레딧 비용·구독가 등 가격 값. `price.*` 키를 읽는다.
 *
 * 값이 없으면 0 — 가격을 앱에 박아 두지 않는다는 원칙이라, 정해지기 전의 기본값이 0 이다.
 */
export const pricing = {
  value(key: string): number {
    return remoteConfig.int(`price.${key}`)
  },
  /** "₩5,900" 꼴. 0 이면 "₩0" 으로 나온다 — 가격이 정해지기 전의 표시다. */
  wonLabel(key: string): string {
    return `₩${pricing.value(key).toLocaleString('ko-KR')}`
  },
}

/** 렌더 안에서 값을 구독할 때. 키가 없으면 fallback. */
export function useRemoteString(key: string, fallback = ''): string {
  return useRemoteConfigStore((state) => {
    const value = state.values[key] ?? ''
    return value.length === 0 ? fallback : value
  })
}

export function useRemoteInt(key: string, fallback = 0): number {
  return useRemoteConfigStore((state) => {
    const raw = state.values[key]
    if (raw === undefined) return fallback
    const value = Number.parseInt(raw, 10)
    return Number.isFinite(value) ? value : fallback
  })
}

export function usePrice(key: string): number {
  return useRemoteInt(`price.${key}`, 0)
}

/** 여자친구 단계 번호 (`game.girlfriend_stage`, 폴백 3). */
export function useGirlfriendStage(): number {
  return useRemoteConfigStore((state) => parseGirlfriendStage(state.values['game.girlfriend_stage']))
}

/** 게스트가 펼쳐 볼 수 있는 숏츠 수 (`guest.shorts_limit`, 폴백 3). */
export function useGuestShortsLimit(): number {
  return useRemoteInt('guest.shorts_limit', GUEST_SHORTS_LIMIT_FALLBACK)
}

/**
 * 탐색 노출 순서 (`explore.preferred_order`, 폴백 [2,5,8]).
 * 셀렉터가 새 배열을 돌려주면 매 렌더 다시 그리므로 원문 문자열만 구독하고 파싱은 메모한다.
 */
export function useExplorePreferredOrder(): number[] {
  const raw = useRemoteConfigStore((state) => state.values['explore.preferred_order'])
  return useMemo(() => parseExplorePreferredOrder(raw), [raw])
}

/** 행동 탭 목록 (`action.categories`). 없거나 깨졌으면 `null` — 호출부가 내장 목록을 쓴다. */
export function useActionCategories(locale: string): ResolvedActionCategory[] | null {
  const raw = useRemoteConfigStore((state) => state.values['action.categories'])
  return useMemo(() => parseActionCategories(raw, locale), [raw, locale])
}

/** 크레딧 유효기간·환불 기간 문구 (`credit.paid_expire_months` 폴백 12 / `payment.self_cancel_days` 폴백 7). */
export function useCreditPolicyCopy(locale: AppLocale): CreditPolicyCopy {
  const months = useRemoteInt('credit.paid_expire_months', CREDIT_EXPIRE_MONTHS_FALLBACK)
  const days = useRemoteInt('payment.self_cancel_days', SELF_CANCEL_DAYS_FALLBACK)
  return useMemo(() => creditPolicyCopy((key, params) => translate(locale, key, params), months, days), [locale, months, days])
}

/** 이 캐릭터·단계의 통화 영상 배속 — 대기 영상처럼 렌더에서 구독할 때. */
export function useCallVideoRate(characterId: number, stage?: number | null): number {
  return useRemoteConfigStore((state) => resolveCallVideoRate(state.values[CALL_VIDEO_RATE_KEY], characterId, stage, CALL_VIDEO_RATE))
}

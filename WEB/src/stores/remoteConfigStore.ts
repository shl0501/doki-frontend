import { create } from 'zustand'
import { systemApi } from '../api/systemApi'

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

import { useEffect } from 'react'
import { create } from 'zustand'
import { paymentApi } from '../api/paymentApi'

/**
 * 해외 접속자 무료(서버 `pricing.overseas_free`, 2026-10-07).
 *
 * 서버가 `GET /api/v1/credits/packages` 의 `free_access` 로 알려 준다. true 면 이 접속자는
 * 크레딧이 드는 모든 것을 무료로 쓴다 — 충전 버튼·가격·결제 화면(PayPal 포함)·결제 내역·크레딧
 * 잔액을 감춘다. 잠금·가격은 서버가 이미 풀어서(가격 0, locked=false) 내려 준다.
 *
 * 모르는 동안(응답 전·실패·옛 서버)은 false — 지금 그대로 보인다.
 */
interface PricingState {
  freeAccess: boolean
  loaded: boolean
  load: () => Promise<void>
}

let inflight: Promise<void> | null = null

export const usePricingStore = create<PricingState>((set) => ({
  freeAccess: false,
  loaded: false,
  load: () => {
    inflight ??= paymentApi
      .catalog()
      .then((catalog) => set({ freeAccess: catalog.freeAccess, loaded: true }))
      .catch(() => {
        // 못 읽으면 다음에 다시 묻는다. 그동안은 유료 화면 그대로다.
        inflight = null
      })
    return inflight
  },
}))

/** 해외 무료 접속자인가. 처음 부를 때 서버에 한 번 묻는다. */
export function useFreeAccess(): boolean {
  const freeAccess = usePricingStore((state) => state.freeAccess)
  const loaded = usePricingStore((state) => state.loaded)
  useEffect(() => {
    if (!loaded) void usePricingStore.getState().load()
  }, [loaded])
  return freeAccess
}

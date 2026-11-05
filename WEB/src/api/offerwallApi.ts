import { apiFetch } from './client'
import { parseOfferwallProviders, type OfferwallProvider } from '../domain/offerwall'

/** 무료 크레딧 충전소(오퍼월). */
export const offerwallApi = {
  /**
   * GET /api/v1/offerwall/providers — 지금 열 수 있는 충전소. 빈 목록이면 기능이 꺼진 것이다.
   *
   * **던지지 않는다.** 이 엔드포인트가 없는 구버전 서버(404)·네트워크 오류·형식 오류는 모두
   * 빈 목록으로 돌려준다 — 기존 사용자에게는 아무것도 달라지지 않아야 한다. 호출부 취소만 다시 던진다.
   */
  providers: async (signal?: AbortSignal): Promise<OfferwallProvider[]> => {
    try {
      const raw = await apiFetch<unknown>('/api/v1/offerwall/providers', {
        auth: 'required',
        cache: 'no-store',
        signal,
      })
      return parseOfferwallProviders(raw)
    } catch (error) {
      if (signal?.aborted) throw error
      return []
    }
  },
}

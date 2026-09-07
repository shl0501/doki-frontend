import { apiFetch } from './client'

/**
 * 공지사항과 운영 설정 — iOS `SystemAPI.swift` 대응. 둘 다 DB 가 원본이라 앱 업데이트 없이 바뀐다.
 *
 * **둘 다 절대 던지지 않는다.** 서버가 없거나 실패하면 빈 값으로 떨어지고,
 * 호출부는 내장 기본값으로 돈다.
 */

export interface Notice {
  id: number
  title: string
  body: string
  is_pinned: boolean
  created_at: string
}

const SYSTEM_TIMEOUT_MS = 10_000

export const systemApi = {
  /** GET /api/v1/app/config → {키: 문자열값}. 실패 시 `{}`. */
  config: async (): Promise<Record<string, string>> => {
    try {
      const raw = await apiFetch<Record<string, unknown>>('/api/v1/app/config', {
        auth: 'none',
        timeoutMs: SYSTEM_TIMEOUT_MS,
      })
      if (!raw || typeof raw !== 'object') return {}
      const out: Record<string, string> = {}
      for (const [key, value] of Object.entries(raw)) {
        if (typeof value === 'string') out[key] = value
        else if (typeof value === 'number' || typeof value === 'boolean') out[key] = String(value)
      }
      return out
    } catch {
      return {}
    }
  },

  /** GET /api/v1/notices → {notices:[…]}. 실패 시 `[]`. */
  notices: async (): Promise<Notice[]> => {
    try {
      const response = await apiFetch<{ notices?: Notice[] }>('/api/v1/notices', {
        auth: 'none',
        timeoutMs: SYSTEM_TIMEOUT_MS,
      })
      return Array.isArray(response?.notices) ? response.notices : []
    } catch {
      return []
    }
  },

  /**
   * 고객센터 메일 폴백(iOS SystemAPI.fallbackSupportEmail). 서버 설정 `support_email` 이 원본이다.
   * support@dokilabs.com 은 받는 사람이 없는 자리 표시였다 — 실제 계정으로(iOS 898f5db).
   */
  fallbackSupportEmail: 'owner@example.com',
}

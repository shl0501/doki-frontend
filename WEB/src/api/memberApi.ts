import { apiFetch } from './client'
import type { MemberMe } from './types'

/** iOS `MemberAPI.swift` 대응. 크레딧 잔액의 유일한 출처다(별도 credits API 는 안 쓴다). */
export const memberApi = {
  /** GET /api/v1/members/me */
  me: (signal?: AbortSignal) =>
    apiFetch<MemberMe>('/api/v1/members/me', { auth: 'required', signal }),
}

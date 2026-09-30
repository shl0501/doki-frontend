import { apiFetch } from './client'

export interface IdentityVerificationResult {
  verified: boolean
  verified_at?: string | null
  birth_date?: string | null
  gender?: string | null
  is_adult: boolean
  /** 이번 인증으로 받은 앱 사전신청 보너스 크레딧. 받지 않았으면 0. */
  preregister_bonus_credits?: number
}

export interface IdentityVerificationConfig {
  store_id: string
  channel_key: string
}

export const identityVerificationApi = {
  config: (signal?: AbortSignal) =>
    apiFetch<IdentityVerificationConfig>('/api/v1/identity/config', {
      auth: 'required',
      cache: 'no-store',
      signal,
    }),

  /** identityVerificationId로 포트원 결과를 조회한 뒤 현재 회원에게 귀속한다. */
  complete: (identityVerificationId: string, signal?: AbortSignal) =>
    apiFetch<IdentityVerificationResult>('/api/v1/identity/verify', {
      method: 'POST',
      body: { identity_verification_id: identityVerificationId },
      auth: 'required',
      timeoutMs: 30_000,
      signal,
    }),

  me: (signal?: AbortSignal) =>
    apiFetch<IdentityVerificationResult>('/api/v1/identity/me', {
      auth: 'required',
      cache: 'no-store',
      signal,
    }),
}

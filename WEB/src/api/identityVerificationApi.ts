import { apiFetch } from './client'

export interface IdentityVerificationResult {
  verified: boolean
  verified_at?: string | null
  birth_date?: string | null
  name?: string | null
  phone_number?: string | null
  age_requirement_met: boolean
}

export const identityVerificationApi = {
  /** identityVerificationId로 포트원 결과를 조회한 뒤 현재 회원에게 귀속한다. */
  complete: (identityVerificationId: string, signal?: AbortSignal) =>
    apiFetch<IdentityVerificationResult>('/api/v1/identity-verifications/complete', {
      method: 'POST',
      body: { identity_verification_id: identityVerificationId },
      auth: 'required',
      timeoutMs: 30_000,
      signal,
    }),

  me: (signal?: AbortSignal) =>
    apiFetch<IdentityVerificationResult>('/api/v1/identity-verifications/me', {
      auth: 'required',
      cache: 'no-store',
      signal,
    }),
}

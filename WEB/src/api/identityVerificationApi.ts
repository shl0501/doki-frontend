import { apiFetch } from './client'

export interface IdentityVerificationResult {
  verified: boolean
  verified_at?: string | null
  birth_date?: string | null
  gender?: string | null
  is_adult: boolean
  /** 이번 인증으로 받은 앱 사전신청 보너스 크레딧. 받지 않았으면 0. */
  preregister_bonus_credits?: number
  /**
   * 접속 지역까지 본 성인 잠금 안내(서버 2026-10-07~). null 이면 성인 콘텐츠가 열려 있다.
   * identity=본인인증 · self_declare=해외 "18세 이상" 확인 · blocked=이 지역 불가.
   * 필드가 없으면(옛 서버) 지금처럼 본인인증으로 본다.
   */
  adult_gate?: AdultGate | null
  /** 접속 국가(ISO 3166-1). CloudFront 헤더가 없으면 KR. */
  viewer_country?: string
}

export type AdultGate = 'identity' | 'self_declare' | 'blocked' | 'underage'

export interface AdultSelfDeclarationResult {
  adult_gate: AdultGate | null
  self_declared_at?: string | null
  country?: string | null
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

  /** 해외 접속자의 "18세 이상입니다" 자기 신고. 국내 접속이면 409(본인인증 안내). */
  selfDeclareAdult: (signal?: AbortSignal) =>
    apiFetch<AdultSelfDeclarationResult>('/api/v1/members/me/adult-self-declaration', {
      method: 'POST',
      body: { is_adult: true },
      auth: 'required',
      signal,
    }),

  me: (signal?: AbortSignal) =>
    apiFetch<IdentityVerificationResult>('/api/v1/identity/me', {
      auth: 'required',
      cache: 'no-store',
      signal,
    }),
}

import { apiFetch } from './client'

export interface MemberConsent {
  terms_version: number | null
  required_terms_agreed_at: string | null
  marketing_opt_in: boolean
  marketing_updated_at: string | null
}

export interface ConsentResponse {
  current_version: number
  consent: MemberConsent | null
}

/** 회원 약관·마케팅 수신 동의의 서버 원본. */
export const consentApi = {
  get: (signal?: AbortSignal) =>
    apiFetch<ConsentResponse>('/api/v1/members/me/consent', {
      auth: 'required',
      cache: 'no-store',
      signal,
    }),

  /** 가입 직후 필수 약관과 선택 마케팅 동의를 한 트랜잭션으로 기록한다. */
  accept: (termsVersion: number, marketingOptIn: boolean) =>
    apiFetch<ConsentResponse>('/api/v1/members/me/consent', {
      method: 'PUT',
      auth: 'required',
      body: {
        terms_version: termsVersion,
        marketing_opt_in: marketingOptIn,
        source: 'web',
      },
    }),

  /** 설정에서 마케팅 수신 상태만 바꾸고 철회·재동의 이력을 남긴다. */
  updateMarketing: (marketingOptIn: boolean) =>
    apiFetch<ConsentResponse>('/api/v1/members/me/consent/marketing', {
      method: 'PATCH',
      auth: 'required',
      body: { marketing_opt_in: marketingOptIn, source: 'web' },
    }),
}

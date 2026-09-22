import { apiFetch } from './client'

/**
 * GET /api/v1/terms — iOS `TermsAPI.swift` 대응. 약관은 DB 가 원본이다. 번들 `TERMS_DOCUMENTS` 의
 * body 는 서버에 못 닿았을 때(첫 실행 오프라인, 또는 아직 라우트가 없는 지금)만 쓰는 폴백이다.
 *
 * 이 함수는 던진다 — 폴백 결정은 `termsStore.refresh` 가 한다.
 */

export interface TermsApiDocument {
  doc_key: string
  version: number
  locale: string
  jurisdiction: string
  title: string
  body: string
}

export interface TermsApiResponse {
  consent_version: number
  locale: string
  jurisdiction: string
  documents: TermsApiDocument[]
}

export const termsApi = {
  fetch: (locale: string, jurisdiction = 'GLOBAL') => {
    const query = new URLSearchParams({ locale, jurisdiction })
    return apiFetch<TermsApiResponse>(`/api/v1/terms?${query}`, { auth: 'none', timeoutMs: 10_000 })
  },
}

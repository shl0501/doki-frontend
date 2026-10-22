/** 서버 DB의 법적 문서 키와 클라이언트 표시 정의. */
import { translate, type AppLocale } from '../i18n/locale.ts'

export type TermsDocumentId =
  | 'termsOfService'
  | 'privacyPolicy'
  | 'privacyConsent'
  | 'marketing'
  | 'paymentTerms'
  | 'paymentPrivacyConsent'
  | 'paymentThirdParty'
  | 'identityPrivacyConsent'

export interface TermsDocumentDef {
  id: TermsDocumentId
  /** 번역 키. */
  title: string
}

/** 요청 언어의 게시 문서가 없을 때 다른 언어의 법적 문서를 대신 보여 주지 않는다 — 안내 문구만 그 언어로. */
export function termsUnavailableBody(id: TermsDocumentId, locale: AppLocale): string {
  return translate(locale, 'terms.unavailable', { title: translate(locale, TERMS_DOCUMENTS[id].title) })
}

export const TERMS_DOCUMENTS: Record<TermsDocumentId, TermsDocumentDef> = {
  termsOfService: {
    id: 'termsOfService',
    title: 'terms.title.termsOfService',
  },
  privacyPolicy: {
    id: 'privacyPolicy',
    title: 'terms.privacyPolicy',
  },
  privacyConsent: {
    id: 'privacyConsent',
    title: 'terms.title.privacyConsent',
  },
  marketing: {
    id: 'marketing',
    title: 'terms.title.marketing',
  },
  paymentTerms: {
    id: 'paymentTerms',
    title: 'terms.title.paymentTerms',
  },
  paymentPrivacyConsent: {
    id: 'paymentPrivacyConsent',
    title: 'terms.title.paymentPrivacyConsent',
  },
  paymentThirdParty: {
    id: 'paymentThirdParty',
    title: 'terms.title.paymentThirdParty',
  },
  identityPrivacyConsent: {
    id: 'identityPrivacyConsent',
    title: 'terms.title.identityPrivacyConsent',
  },
}

export const ALL_TERMS_DOCUMENTS: TermsDocumentDef[] = [
  TERMS_DOCUMENTS.termsOfService,
  TERMS_DOCUMENTS.privacyPolicy,
  TERMS_DOCUMENTS.privacyConsent,
  TERMS_DOCUMENTS.marketing,
  TERMS_DOCUMENTS.paymentTerms,
  TERMS_DOCUMENTS.paymentPrivacyConsent,
  TERMS_DOCUMENTS.paymentThirdParty,
  TERMS_DOCUMENTS.identityPrivacyConsent,
]

/** 서버 doc_key → 앱 문서 id. 구형 통합 키 `privacy`는 분리 게시 전까지 호환한다. */
export const TERMS_DOC_KEY_MAP: Record<string, TermsDocumentId[]> = {
  terms_of_service: ['termsOfService'],
  privacy_policy: ['privacyPolicy'],
  privacy_consent: ['privacyConsent'],
  marketing: ['marketing'],
  payment_terms: ['paymentTerms'],
  payment_privacy_consent: ['paymentPrivacyConsent'],
  payment_third_party: ['paymentThirdParty'],
  identity_privacy_consent: ['identityPrivacyConsent'],
  // 새 4종 문서 게시 전 운영 DB의 기존 통합 문서 호환.
  privacy: ['privacyPolicy', 'privacyConsent'],
}

export interface ConsentItemDef {
  id: string
  /** 번역 키. */
  title: string
  isRequired: boolean
  document: TermsDocumentId | null
}

export const CONSENT_ITEMS: ConsentItemDef[] = [
  { id: 'age', title: 'terms.consent.age', isRequired: true, document: null },
  { id: 'tos', title: 'terms.consent.termsOfService', isRequired: true, document: 'termsOfService' },
  { id: 'privacy', title: 'terms.title.privacyConsent', isRequired: true, document: 'privacyConsent' },
  { id: 'marketing', title: 'terms.title.marketing', isRequired: false, document: 'marketing' },
]

/** 결제(구독·충전) 동의 항목 — [번역 키, 문서]. 플랜 화면과 충전 시트가 같이 쓴다. */
export const PAYMENT_CONSENTS = [
  ['terms.title.paymentTerms', 'paymentTerms'],
  ['terms.consent.paymentPrivacy', 'paymentPrivacyConsent'],
  ['terms.consent.paymentThirdParty', 'paymentThirdParty'],
] as const satisfies readonly (readonly [string, TermsDocumentId])[]

/** 이 모듈이 화면에 넘기는 번역 키 전부 — 커버리지 테스트가 펼친다. */
export const TERMS_KEYS: readonly string[] = [
  'terms.unavailable',
  ...ALL_TERMS_DOCUMENTS.map((document) => document.title),
  ...CONSENT_ITEMS.map((item) => item.title),
  ...PAYMENT_CONSENTS.map(([key]) => key),
]

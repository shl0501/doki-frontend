/** 서버 DB의 법적 문서 키와 클라이언트 표시 정의. */
export type TermsDocumentId =
  | 'termsOfService'
  | 'privacyPolicy'
  | 'privacyConsent'
  | 'marketing'

export interface TermsDocumentDef {
  id: TermsDocumentId
  title: string
  body: string
}

const unavailable = (title: string) => `최신 ${title}을 불러오지 못했습니다.

네트워크 연결을 확인한 뒤 다시 시도해 주세요. 법적 문서는 서버에서 게시한 최신 버전이 표시되며, 필수 문서를 불러오기 전에는 동의를 완료할 수 없습니다.`

export const TERMS_DOCUMENTS: Record<TermsDocumentId, TermsDocumentDef> = {
  termsOfService: {
    id: 'termsOfService',
    title: '서비스 이용약관',
    body: unavailable('서비스 이용약관'),
  },
  privacyPolicy: {
    id: 'privacyPolicy',
    title: '개인정보처리방침',
    body: unavailable('개인정보처리방침'),
  },
  privacyConsent: {
    id: 'privacyConsent',
    title: '개인정보 수집·이용 동의',
    body: unavailable('개인정보 수집·이용 동의'),
  },
  marketing: {
    id: 'marketing',
    title: '광고성 정보 앱 푸시 수신 동의',
    body: unavailable('광고성 정보 앱 푸시 수신 동의'),
  },
}

export const ALL_TERMS_DOCUMENTS: TermsDocumentDef[] = [
  TERMS_DOCUMENTS.termsOfService,
  TERMS_DOCUMENTS.privacyPolicy,
  TERMS_DOCUMENTS.privacyConsent,
  TERMS_DOCUMENTS.marketing,
]

/** 서버 doc_key → 앱 문서 id. 구형 통합 키 `privacy`는 분리 게시 전까지 호환한다. */
export const TERMS_DOC_KEY_MAP: Record<string, TermsDocumentId[]> = {
  terms_of_service: ['termsOfService'],
  privacy_policy: ['privacyPolicy'],
  privacy_consent: ['privacyConsent'],
  marketing: ['marketing'],
  // 새 4종 문서 게시 전 운영 DB의 기존 통합 문서 호환.
  privacy: ['privacyPolicy', 'privacyConsent'],
}

export interface ConsentItemDef {
  id: string
  title: string
  isRequired: boolean
  document: TermsDocumentId | null
}

export const CONSENT_ITEMS: ConsentItemDef[] = [
  { id: 'age', title: '만 14세 이상입니다', isRequired: true, document: null },
  { id: 'tos', title: '서비스 이용약관 동의', isRequired: true, document: 'termsOfService' },
  { id: 'privacy', title: '개인정보 수집·이용 동의', isRequired: true, document: 'privacyConsent' },
  { id: 'marketing', title: '광고성 정보 앱 푸시 수신 동의', isRequired: false, document: 'marketing' },
]

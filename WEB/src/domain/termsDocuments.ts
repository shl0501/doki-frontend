/** 서버 DB의 법적 문서 키와 클라이언트 표시 정의. */
import type { AppLocale } from '../i18n/locale'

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
  title: string
  body: string
}

const unavailable = (title: string) => `최신 ${title}을 불러오지 못했습니다.

네트워크 연결을 확인한 뒤 다시 시도해 주세요. 법적 문서는 서버에서 게시한 최신 버전이 표시되며, 필수 문서를 불러오기 전에는 동의를 완료할 수 없습니다.`

const englishTitles: Record<TermsDocumentId, string> = {
  termsOfService: 'Terms of Service',
  privacyPolicy: 'Privacy Policy',
  privacyConsent: 'Consent to Collection and Use of Personal Information',
  marketing: 'Consent to Promotional Push Notifications',
  paymentTerms: 'Payment Service Terms',
  paymentPrivacyConsent: 'Consent to Collection and Use of Payment Information',
  paymentThirdParty: 'Consent to Payment-Information Sharing',
  identityPrivacyConsent: 'Consent to Collection and Use for Identity Verification',
}

const hindiTitles: Record<TermsDocumentId, string> = {
  termsOfService: 'सेवा की शर्तें',
  privacyPolicy: 'गोपनीयता नीति',
  privacyConsent: 'व्यक्तिगत जानकारी के संग्रह और उपयोग की सहमति',
  marketing: 'प्रचार संबंधी पुश सूचनाएँ पाने की सहमति',
  paymentTerms: 'भुगतान सेवा की शर्तें',
  paymentPrivacyConsent: 'भुगतान संबंधी जानकारी के संग्रह और उपयोग की सहमति',
  paymentThirdParty: 'भुगतान संबंधी जानकारी साझा करने की सहमति',
  identityPrivacyConsent: 'पहचान सत्यापन के लिए जानकारी के संग्रह और उपयोग की सहमति',
}

const spanishTitles: Record<TermsDocumentId, string> = {
  termsOfService: 'Términos del servicio',
  privacyPolicy: 'Política de privacidad',
  privacyConsent: 'Consentimiento para la recopilación y el uso de datos personales',
  marketing: 'Consentimiento para notificaciones push promocionales',
  paymentTerms: 'Términos del servicio de pago',
  paymentPrivacyConsent: 'Consentimiento para la recopilación y el uso de datos de pago',
  paymentThirdParty: 'Consentimiento para compartir datos de pago',
  identityPrivacyConsent: 'Consentimiento para la recopilación y el uso de datos para la verificación de identidad',
}

const japaneseTitles: Record<TermsDocumentId, string> = {
  termsOfService: '利用規約',
  privacyPolicy: 'プライバシーポリシー',
  privacyConsent: '個人情報の収集・利用への同意',
  marketing: '広告・キャンペーン通知の受信同意',
  paymentTerms: '決済サービス利用規約',
  paymentPrivacyConsent: '決済情報の収集・利用への同意',
  paymentThirdParty: '決済情報の第三者提供への同意',
  identityPrivacyConsent: '本人確認情報の収集・利用への同意',
}

/** 요청 언어의 게시 문서가 없을 때 다른 언어의 법적 문서를 대신 보여 주지 않는다. */
export function termsUnavailableBody(id: TermsDocumentId, locale: AppLocale): string {
  if (locale === 'ko-KR') return TERMS_DOCUMENTS[id].body
  if (locale === 'hi-IN') return `नवीनतम ${hindiTitles[id]} लोड नहीं हो सका।\n\nइंटरनेट कनेक्शन जाँचें और फिर कोशिश करें। कानूनी दस्तावेज़ों में सर्वर पर प्रकाशित नवीनतम संस्करण दिखाया जाता है। आपकी चुनी हुई भाषा में ज़रूरी दस्तावेज़ उपलब्ध होने तक सहमति पूरी नहीं की जा सकती।`
  if (locale === 'es-ES') return `No pudimos cargar la versión más reciente de: ${spanishTitles[id]}.

Revisa tu conexión de red e inténtalo de nuevo. Los documentos legales muestran la versión más reciente publicada por el servidor, y no puedes completar el consentimiento hasta que los documentos obligatorios estén disponibles en el idioma que elegiste.`
  if (locale === 'ja-JP') return `最新の${japaneseTitles[id]}を読み込めませんでした。

ネットワーク接続を確認して、もう一度お試しください。法的文書にはサーバーで公開された最新版が表示され、選択した言語の必須文書を利用できるまで同意を完了できません。`
  return `We couldn't load the latest ${englishTitles[id]}.

Check your network connection and try again. Legal documents display the latest version published by the server, and consent cannot be completed until the required documents are available in your selected language.`
}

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
  paymentTerms: {
    id: 'paymentTerms',
    title: '결제 서비스 이용약관',
    body: unavailable('결제 서비스 이용약관'),
  },
  paymentPrivacyConsent: {
    id: 'paymentPrivacyConsent',
    title: '결제 개인정보 수집·이용 동의',
    body: unavailable('결제 개인정보 수집·이용 동의'),
  },
  paymentThirdParty: {
    id: 'paymentThirdParty',
    title: '결제 개인정보 제3자 제공 동의',
    body: unavailable('결제 개인정보 제3자 제공 동의'),
  },
  identityPrivacyConsent: {
    id: 'identityPrivacyConsent',
    title: '본인확인 개인정보 수집·이용 동의',
    body: unavailable('본인확인 개인정보 수집·이용 동의'),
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
  title: string
  isRequired: boolean
  document: TermsDocumentId | null
}

export const CONSENT_ITEMS: ConsentItemDef[] = [
  { id: 'age', title: '만 16세 이상입니다', isRequired: true, document: null },
  { id: 'tos', title: '서비스 이용약관 동의', isRequired: true, document: 'termsOfService' },
  { id: 'privacy', title: '개인정보 수집·이용 동의', isRequired: true, document: 'privacyConsent' },
  { id: 'marketing', title: '광고성 정보 앱 푸시 수신 동의', isRequired: false, document: 'marketing' },
]

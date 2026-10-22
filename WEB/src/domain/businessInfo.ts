import { translate, type AppLocale } from '../i18n/locale.ts'

/**
 * 사업자등록증(2026-09-06 발급)과 운영자가 확정한 대표 연락처. 고유명사·번호라 번역하지 않는다 —
 * 사전에는 항목 이름(라벨)만 있다.
 */
const BUSINESS_NAME = '도키랩스'
const BUSINESS_REPRESENTATIVE = '이상현'
const BUSINESS_REGISTRATION_NUMBER = '459-10-03154'
const BUSINESS_ADDRESS = '서울특별시 노원구 월계동 500-17'
const BUSINESS_PHONE = '010-2308-6047'
const BUSINESS_SUPPORT_EMAIL = 'owner@example.com'

/**
 * 서버 company_info 의 한국어 라벨 → 번역 키. 한국어 값은 서버 라벨 그대로라 한국어 화면은 서버 문장과 같다.
 * 모르는 라벨은 그대로 둔다.
 */
const SERVER_LABEL_KEYS: Readonly<Record<string, string>> = {
  상호: 'business.trade',
  상호명: 'business.name',
  사업자명: 'business.businessName',
  대표자: 'business.ceo',
  대표자명: 'business.representative',
  '대표 이름': 'business.ceoName',
  사업자등록번호: 'business.registrationNumber',
  '통신판매업 신고번호': 'business.mailOrderNumber',
  '사업장 주소': 'business.address',
  사업장소재지: 'business.location',
  전화: 'business.phone',
  대표전화번호: 'business.mainPhone',
  고객지원: 'business.support',
  전자우편: 'business.email',
}

/** 이 모듈이 번역하는 라벨 키 전부 — 커버리지 테스트가 펼친다. */
export const BUSINESS_KEYS: readonly string[] = Object.values(SERVER_LABEL_KEYS)

/**
 * 서버 운영 설정이 아직 비어 있어도 심사 페이지에서 숨기면 안 되는 확정 사업자 정보.
 * 통신판매업 신고번호처럼 확정되지 않은 값은 절대 임의로 만들지 않고 서버 company_info가
 * 내려오는 즉시 법정 표시 항목만 사용한다.
 */
export function confirmedBusinessInfo(locale: AppLocale): string {
  return ([
    ['business.name', BUSINESS_NAME],
    ['business.representative', BUSINESS_REPRESENTATIVE],
    ['business.registrationNumber', BUSINESS_REGISTRATION_NUMBER],
    ['business.address', BUSINESS_ADDRESS],
    ['business.phone', BUSINESS_PHONE],
    ['business.support', BUSINESS_SUPPORT_EMAIL],
  ] as const).map(([label, value]) => `${translate(locale, label)}: ${value}`).join('\n')
}

/** 사업장 주소의 층·호수는 표시하지 않고 법정 항목만 현지화한다. */
export function localizedBusinessInfo(raw: string, locale: AppLocale): string {
  const source = raw.trim().split('\n').map((line) => {
    const separator = line.indexOf(':')
    if (separator < 0) return line
    const key = line.slice(0, separator).trim()
    if (key !== '사업장 주소' && key !== '사업장소재지') return line
    const address = line.slice(separator + 1).split(',')[0].replace(/\s+\d+층.*$/, '').replace(/\s+\d+호.*$/, '').trim()
    return `${key}: ${address}`
  }).join('\n')
  if (!source) return confirmedBusinessInfo(locale)
  return source.split('\n').map((line) => {
    const separator = line.indexOf(':')
    if (separator < 0) return line
    const prefix = line.slice(0, separator)
    const label = prefix.trim()
    const key = SERVER_LABEL_KEYS[label]
    // 라벨 글자만 바꾸고 공백·값은 그대로 둔다(한국어는 번역 값이 서버 라벨과 같아 줄이 그대로다).
    return key ? `${prefix.replace(label, translate(locale, key))}${line.slice(separator)}` : line
  }).join('\n')
}

import type { AppLocale } from '../i18n/locale'

/** 사업자등록증(2026-09-06 발급)과 운영자가 확정한 대표 연락처. */
const BUSINESS_ADDRESS = '서울특별시 노원구 월계동 500-17'
const BUSINESS_PHONE = '010-2308-6047'

/**
 * 서버 운영 설정이 아직 비어 있어도 심사 페이지에서 숨기면 안 되는 확정 사업자 정보.
 * 통신판매업 신고번호처럼 확정되지 않은 값은 절대 임의로 만들지 않고 서버 company_info가
 * 내려오는 즉시 법정 표시 항목만 사용한다.
 */
export function confirmedBusinessInfo(locale: AppLocale): string {
  if (locale === 'ko-KR') {
    return [
      '상호명: 도키랩스',
      '대표자명: 이상현',
      '사업자등록번호: 459-10-03154',
      `사업장 주소: ${BUSINESS_ADDRESS}`,
      `전화: ${BUSINESS_PHONE}`,
      '고객지원: owner@example.com',
    ].join('\n')
  }
  if (locale === 'hi-IN') {
    return [
      'व्यवसाय का नाम: 도키랩스',
      'प्रतिनिधि: 이상현',
      'व्यवसाय पंजीकरण नंबर: 459-10-03154',
      `व्यवसाय का पता: ${BUSINESS_ADDRESS}`,
      `फ़ोन: ${BUSINESS_PHONE}`,
      'सहायता: owner@example.com',
    ].join('\n')
  }
  if (locale === 'es-ES') {
    return [
      'Razón social: 도키랩스',
      'Representante: 이상현',
      'N.º de registro comercial: 459-10-03154',
      `Dirección comercial: ${BUSINESS_ADDRESS}`,
      `Teléfono: ${BUSINESS_PHONE}`,
      'Soporte: owner@example.com',
    ].join('\n')
  }
  if (locale === 'ja-JP') {
    return [
      '事業者名: 도키랩스',
      '代表者: 이상현',
      '事業者登録番号: 459-10-03154',
      `事業所所在地: ${BUSINESS_ADDRESS}`,
      `電話: ${BUSINESS_PHONE}`,
      'サポート: owner@example.com',
    ].join('\n')
  }
  return [
    'Business name: 도키랩스',
    'Representative: 이상현',
    'Business registration no.: 459-10-03154',
    `Business address: ${BUSINESS_ADDRESS}`,
    `Phone: ${BUSINESS_PHONE}`,
    'Support: owner@example.com',
  ].join('\n')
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
  if (locale === 'ko-KR') return source
  const labels = locale === 'ja-JP'
    ? { 상호: '事業者名', 상호명: '事業者名', 사업자명: '事業者名', 대표자: '代表者', 대표자명: '代表者', '대표 이름': '代表者', 사업자등록번호: '事業者登録番号', '통신판매업 신고번호': '通信販売業届出番号', '사업장 주소': '事業所所在地', 사업장소재지: '事業所所在地', 전화: '電話', 대표전화번호: '代表電話番号', 고객지원: 'サポート', 전자우편: 'メール' }
    : locale === 'hi-IN' ? { 상호: 'व्यवसाय का नाम', 상호명: 'व्यवसाय का नाम', 사업자명: 'व्यवसाय का नाम', 대표자: 'प्रतिनिधि', 대표자명: 'प्रतिनिधि', '대표 이름': 'प्रतिनिधि', 사업자등록번호: 'व्यवसाय पंजीकरण नंबर', '통신판매업 신고번호': 'ऑनलाइन बिक्री पंजीकरण नंबर', '사업장 주소': 'व्यवसाय का पता', 사업장소재지: 'व्यवसाय का पता', 전화: 'फ़ोन', 대표전화번호: 'फ़ोन', 고객지원: 'सहायता', 전자우편: 'ईमेल' }
    : locale === 'es-ES' ? { 상호: 'Razón social', 상호명: 'Razón social', 사업자명: 'Razón social', 대표자: 'Representante', 대표자명: 'Representante', '대표 이름': 'Representante', 사업자등록번호: 'N.º de registro comercial', '통신판매업 신고번호': 'N.º de registro de venta en línea', '사업장 주소': 'Dirección comercial', 사업장소재지: 'Dirección comercial', 전화: 'Teléfono', 대표전화번호: 'Teléfono', 고객지원: 'Soporte', 전자우편: 'Correo electrónico' } : { 상호: 'Business name', 상호명: 'Business name', 사업자명: 'Business name', 대표자: 'Representative', 대표자명: 'Representative', '대표 이름': 'Representative', 사업자등록번호: 'Business registration no.', '통신판매업 신고번호': 'Mail-order business registration no.', '사업장 주소': 'Business address', 사업장소재지: 'Business address', 전화: 'Phone', 대표전화번호: 'Phone', 고객지원: 'Support', 전자우편: 'Email' }
  return source.split('\n').map((line) => {
    const separator = line.indexOf(':')
    if (separator < 0) return line
    const key = line.slice(0, separator).trim() as keyof typeof labels
    return `${labels[key] ?? key}:${line.slice(separator + 1)}`
  }).join('\n')
}

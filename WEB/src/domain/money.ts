/**
 * 결제 통화(ISO 4217). 해외 결제가 붙으면서 서버가 현지 통화를 내려주므로 목록 밖의
 * 코드도 받아들인다. 자주 쓰는 값만 자동완성용으로 나열한다.
 */
export type CurrencyCode = 'KRW' | 'USD' | 'JPY' | 'EUR' | 'GBP' | 'AUD' | 'CAD' | (string & {})

/**
 * 표시 언어와 실제 결제 통화를 분리한다. 환율 변환은 하지 않는다.
 * 원화는 지금처럼(한국어는 ₩, 그 밖의 언어는 KRW 코드) 보이고,
 * 해외 통화는 현지 표기($0.99, ¥120 …)를 쓴다.
 */
export function formatCurrency(amount: number, currency: CurrencyCode, locale: string): string {
  const options: Intl.NumberFormatOptions = { style: 'currency', currency }
  if (currency === 'KRW') options.currencyDisplay = locale === 'ko-KR' ? 'symbol' : 'code'
  try {
    return new Intl.NumberFormat(locale, options).format(amount)
  } catch {
    // 브라우저가 모르는 통화 코드여도 화면이 깨지지 않게 한다.
    return `${currency} ${amount}`
  }
}

/** 통화의 최소 단위 자릿수(USD 2, JPY 0, KRW 0). 포트원 totalAmount 변환에 쓴다. */
export function currencyMinorDigits(currency: CurrencyCode): number {
  try {
    return new Intl.NumberFormat('en-US', { style: 'currency', currency }).resolvedOptions().maximumFractionDigits ?? 2
  } catch {
    return 2
  }
}

/** 표시 금액(0.99 USD)을 통화 최소 단위 정수(99)로 바꾼다. */
export function toMinorUnits(amount: number, currency: CurrencyCode): number {
  return Math.round(amount * 10 ** currencyMinorDigits(currency))
}

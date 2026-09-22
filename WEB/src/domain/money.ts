export type CurrencyCode = 'KRW' | 'USD' | 'JPY' | 'EUR' | 'GBP'

/** 표시 언어와 실제 결제 통화를 분리한다. 환율 변환은 하지 않는다. */
export function formatCurrency(amount: number, currency: CurrencyCode, locale: string): string {
  return new Intl.NumberFormat(locale, {
    style: 'currency',
    currency,
    currencyDisplay: locale === 'ko-KR' ? 'symbol' : 'code',
  }).format(amount)
}

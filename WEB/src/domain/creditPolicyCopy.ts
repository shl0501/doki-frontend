/**
 * 크레딧 유효기간·환불 기간 문구 — 원격 설정 `credit.paid_expire_months`(폴백 12)와
 * `payment.self_cancel_days`(폴백 7)로 만든다. 예전엔 "1년"·"7일"이 번역 문자열에 박혀 있어서
 * 정책이 바뀌면 네 언어 사전을 다 고쳐야 했다.
 *
 * 문장은 사전(`payment.credit*`)에, 기간 말(`payment.period*`)도 사전에 있다. 폴백 값(12개월·7일)에서는
 * 예전 번역 문구와 **글자 하나 다르지 않게** 나온다(테스트가 지킨다).
 */
import type { Translate } from '../i18n/locale.ts'

export interface CreditPolicyCopy {
  /** "결제일로부터 1년 (이후 소멸)" — 상품 카드의 이용기간 칸 */
  validity: string
  /** "충전한 크레딧은 결제한 시점부터 1년 이내에 …" */
  expiry: string
  /** "사용하지 않은 크레딧은 구매 후 7일 이내 전액 환불되며, …" */
  refund: string
}

/** 이 모듈이 쓰는 번역 키 전부. */
export const CREDIT_POLICY_KEYS: readonly string[] = [
  'payment.creditValidity',
  'payment.creditExpiry',
  'payment.creditRefund',
  'payment.periodOneYear',
  'payment.periodYears',
  'payment.periodOneMonth',
  'payment.periodMonths',
]

function period(months: number, t: Translate): string {
  if (months === 12) return t('payment.periodOneYear')
  if (months % 12 === 0) return t('payment.periodYears', { n: months / 12 })
  return months === 1 ? t('payment.periodOneMonth') : t('payment.periodMonths', { n: months })
}

/** 문장 첫 글자를 대문자로("One year from payment") — 대소문자가 없는 문자는 그대로다. */
function capitalized(text: string): string {
  return `${text.charAt(0).toUpperCase()}${text.slice(1)}`
}

export function creditPolicyCopy(t: Translate, expireMonths: number, selfCancelDays: number): CreditPolicyCopy {
  const months = Math.max(1, Math.trunc(expireMonths))
  const days = Math.max(1, Math.trunc(selfCancelDays))
  const params = { period: period(months, t), days }
  return {
    validity: capitalized(t('payment.creditValidity', params)),
    expiry: t('payment.creditExpiry', params),
    refund: t('payment.creditRefund', params),
  }
}

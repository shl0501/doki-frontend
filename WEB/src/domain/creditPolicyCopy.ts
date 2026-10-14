/**
 * 크레딧 유효기간·환불 기간 문구 — 원격 설정 `credit.paid_expire_months`(폴백 12)와
 * `payment.self_cancel_days`(폴백 7)로 만든다. 예전엔 "1년"·"7일"이 번역 문자열에 박혀 있어서
 * 정책이 바뀌면 네 언어 사전을 다 고쳐야 했다.
 *
 * 폴백 값(12개월·7일)에서는 예전 번역 문구와 **글자 하나 다르지 않게** 나온다(테스트가 지킨다).
 */
import type { AppLocale } from '../i18n/locale.ts'

export interface CreditPolicyCopy {
  /** "결제일로부터 1년 (이후 소멸)" — 상품 카드의 이용기간 칸 */
  validity: string
  /** "충전한 크레딧은 결제한 시점부터 1년 이내에 …" */
  expiry: string
  /** "사용하지 않은 크레딧은 구매 후 7일 이내 전액 환불되며, …" */
  refund: string
}

function koPeriod(months: number): string {
  return months % 12 === 0 ? `${months / 12}년` : `${months}개월`
}

function enPeriod(months: number): string {
  if (months === 12) return 'one year'
  if (months % 12 === 0) return `${months / 12} years`
  return months === 1 ? 'one month' : `${months} months`
}

function jaPeriod(months: number): string {
  return months % 12 === 0 ? `${months / 12}年` : `${months}か月`
}

function hiPeriod(months: number): string {
  if (months === 12) return 'एक वर्ष'
  if (months % 12 === 0) return `${months / 12} वर्ष`
  return months === 1 ? 'एक महीने' : `${months} महीने`
}

function esPeriod(months: number): string {
  if (months === 12) return 'un año'
  if (months % 12 === 0) return `${months / 12} años`
  return months === 1 ? 'un mes' : `${months} meses`
}

export function creditPolicyCopy(locale: AppLocale, expireMonths: number, selfCancelDays: number): CreditPolicyCopy {
  const months = Math.max(1, Math.trunc(expireMonths))
  const days = Math.max(1, Math.trunc(selfCancelDays))
  switch (locale) {
    case 'en-US': {
      const period = enPeriod(months)
      return {
        validity: `${period.charAt(0).toUpperCase()}${period.slice(1)} from payment (expires afterwards)`,
        expiry: `Purchased credits can be used within ${period} of payment. Credits not used within that period expire.`,
        refund: `Unused credits are fully refundable within ${days} days of purchase. If partly used, the used portion is deducted from the refund.`,
      }
    }
    case 'ja-JP': {
      const period = jaPeriod(months)
      return {
        validity: `決済日から${period}(以後失効)`,
        expiry: `購入したクレジットは決済時点から${period}以内にご利用いただけます。期間内に使用されなかったクレジットは失効します。`,
        refund: `未使用のクレジットは購入後${days}日以内であれば全額返金されます。一部使用した場合は使用分を差し引いて返金されます。`,
      }
    }
    case 'hi-IN': {
      const period = hiPeriod(months)
      return {
        validity: `भुगतान से ${period} (इसके बाद समाप्त)`,
        expiry: `खरीदे गए क्रेडिट भुगतान से ${period} के भीतर इस्तेमाल किए जा सकते हैं। इस अवधि में इस्तेमाल न किए गए क्रेडिट समाप्त हो जाते हैं।`,
        refund: `इस्तेमाल न किए गए क्रेडिट पर खरीद के ${days} दिनों के भीतर पूरा रिफंड मिलेगा। कुछ क्रेडिट इस्तेमाल होने पर उनके मूल्य को रिफंड से घटाया जाता है।`,
      }
    }
    case 'es-ES': {
      const period = esPeriod(months)
      return {
        validity: `${period.charAt(0).toUpperCase()}${period.slice(1)} desde el pago (vencen después)`,
        expiry: `Los créditos comprados se pueden usar durante ${period} desde el pago. Los créditos no usados en ese período vencen.`,
        refund: `Los créditos no usados se reembolsan por completo dentro de los ${days} días posteriores a la compra. Si usaste una parte, se descuenta lo usado del reembolso.`,
      }
    }
    default: {
      const period = koPeriod(months)
      return {
        validity: `결제일로부터 ${period} (이후 소멸)`,
        expiry: `충전한 크레딧은 결제한 시점부터 ${period} 이내에 사용할 수 있으며, 기간 안에 사용하지 않은 크레딧은 소멸됩니다.`,
        refund: `사용하지 않은 크레딧은 구매 후 ${days}일 이내 전액 환불되며, 일부 사용한 경우 사용분을 공제하고 환불됩니다.`,
      }
    }
  }
}

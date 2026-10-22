import { useEffect, useState } from 'react'
import { paymentApi, type CreditPackageOffer } from '../api/paymentApi'
import { formatCurrency } from '../domain/money'
import { useLocale } from '../i18n/LocaleProvider'
import { useCreditPolicyCopy } from '../stores/remoteConfigStore'
import { useFreeAccess } from '../stores/pricingStore'

interface LandingPricingProps {
  onShowRefundPolicy: () => void
}

/**
 * 로그인 전에도 보이는 판매 상품 안내. 가격표는 결제 화면과 같은 서버 응답을 쓴다.
 *
 * 가격을 못 읽었거나 팔 상품이 없으면 구역을 통째로 숨긴다 — "준비 중"을 공개 화면에
 * 걸어 두면 파는 것처럼 보이면서 살 수는 없는 상태가 된다.
 */
export function LandingPricing({ onShowRefundPolicy }: LandingPricingProps) {
  const { locale, t } = useLocale()
  // 유효기간·환불 기간은 원격 설정(credit.paid_expire_months / payment.self_cancel_days)으로 만든다.
  const policy = useCreditPolicyCopy(locale)
  const [packages, setPackages] = useState<CreditPackageOffer[]>([])
  // 해외 무료 접속자에게는 가격표를 보이지 않는다(살 이유도, 살 길도 없다).
  const freeAccess = useFreeAccess()

  useEffect(() => {
    const controller = new AbortController()
    void paymentApi.packages(controller.signal).then((offers) => {
      setPackages(offers.filter((offer) => (offer.price ?? 0) > 0 && offer.credits > 0))
    }).catch(() => {
      // 가격표가 없으면 구역을 그리지 않는다.
    })
    return () => controller.abort()
  }, [])

  if (freeAccess || packages.length === 0) return null

  return (
    <section id="pricing" className="lp-section">
      <div className="lp-wrap">
        <h2>{t('landing.pricingTitle')}</h2>
        <p className="lp-section__lead">
          {t('landing.pricingBody')}
        </p>
        <ul className="lp-prices">
          {packages.map((offer) => (
            <li key={offer.id} className="lp-price">
              <h3>{offer.credits.toLocaleString(locale)} {t('common.credit')}</h3>
              <strong>{formatCurrency(offer.price ?? 0, offer.currency, locale)}</strong>
              <p>{t('recharge.validity')}: {policy.validity}</p>
            </li>
          ))}
        </ul>
        <p className="lp-prices__refund">
          {policy.expiry}
          {' '}
          {policy.refund}
          {' '}
          <button type="button" onClick={onShowRefundPolicy}>{t('payment.viewRefundPolicy')}</button>
        </p>
      </div>
    </section>
  )
}

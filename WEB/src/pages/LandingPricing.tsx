import { useEffect, useState } from 'react'
import { paymentApi, type CreditPackageOffer } from '../api/paymentApi'
import { formatCurrency } from '../domain/money'
import { useLocale } from '../i18n/LocaleProvider'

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
  const [packages, setPackages] = useState<CreditPackageOffer[]>([])

  useEffect(() => {
    const controller = new AbortController()
    void paymentApi.packages(controller.signal).then((offers) => {
      setPackages(offers.filter((offer) => (offer.price ?? 0) > 0 && offer.credits > 0))
    }).catch(() => {
      // 가격표가 없으면 구역을 그리지 않는다.
    })
    return () => controller.abort()
  }, [])

  if (packages.length === 0) return null

  return (
    <section id="pricing" className="lp-section">
      <div className="lp-wrap">
        <h2>{t('이용 요금')}</h2>
        <p className="lp-section__lead">
          {t('크레딧은 영상통화와 대화의 유료 기능을 이용할 때 차감됩니다. 가격은 부가가치세를 포함한 금액입니다.')}
        </p>
        <ul className="lp-prices">
          {packages.map((offer) => (
            <li key={offer.id} className="lp-price">
              <h3>{offer.credits.toLocaleString(locale)} {t('크레딧')}</h3>
              <strong>{formatCurrency(offer.price ?? 0, offer.currency, locale)}</strong>
              <p>{t('이용기간')}: {t('결제일로부터 1년 (이후 소멸)')}</p>
            </li>
          ))}
        </ul>
        <p className="lp-prices__refund">
          {t('충전한 크레딧은 결제한 시점부터 1년 이내에 사용할 수 있으며, 기간 안에 사용하지 않은 크레딧은 소멸됩니다.')}
          {' '}
          {t('사용하지 않은 크레딧은 구매 후 7일 이내 전액 환불되며, 일부 사용한 경우 사용분을 공제하고 환불됩니다.')}
          {' '}
          <button type="button" onClick={onShowRefundPolicy}>{t('환불 규정 보기')}</button>
        </p>
      </div>
    </section>
  )
}

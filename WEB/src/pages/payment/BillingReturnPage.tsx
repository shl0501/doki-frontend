import { useEffect, useRef, useState } from 'react'
import { useNavigate, useSearchParams } from 'react-router-dom'
import { paymentApi, type SubscriptionSummary } from '../../api/paymentApi'
import { Icon } from '../../components/Icon'
import { ScreenHeader } from '../../components/ScreenHeader'
import { pendingFlow } from '../../payments/pendingFlow'
import { serverPlanName } from '../../config/sampleData'
import { useLocale } from '../../i18n/LocaleProvider'
import './PaymentPages.css'

export default function BillingReturnPage() {
  const { t } = useLocale()
  const navigate = useNavigate()
  const [params] = useSearchParams()
  const started = useRef(false)
  const [setup] = useState(() => pendingFlow.subscription())
  const billingKey = params.get('billingKey')
  const code = params.get('code')
  const [subscription, setSubscription] = useState<SubscriptionSummary | null>(null)
  const [error, setError] = useState<string | null>(() => {
    if (code) return params.get('message') ?? t('payment.billing.notCompleted')
    if (!setup || !billingKey) return t('payment.billing.notFound')
    return null
  })

  useEffect(() => {
    if (started.current) return
    started.current = true
    if (code || !setup || !billingKey) return
    void paymentApi
      .activateSubscription(setup.issue_id, billingKey)
      .then((result) => {
        pendingFlow.clearSubscription()
        setSubscription(result)
      })
      .catch((cause) => setError(cause instanceof Error ? cause.message : t('plans.startFailed')))
  }, [billingKey, code, setup, t])

  return (
    <div className="payment-page">
      <ScreenHeader title={t('payment.billing.title')} onBack={() => navigate('/my/plans', { replace: true })} />
      <main className="payment-result">
        {error ? (
          <>
            <span className="payment-result__icon is-error"><Icon name="priority_high" size={30} bold /></span>
            <h1>{t('payment.billing.failedTitle')}</h1>
            <p>{error}</p>
          </>
        ) : subscription ? (
          <>
            <span className="payment-result__icon is-success"><Icon name="check" size={30} bold /></span>
            <h1>{t('payment.billing.started', { plan: serverPlanName(t, subscription.plan_name) })}</h1>
            <p>{t('payment.billing.autoRenew')}</p>
          </>
        ) : (
          <><div className="spinner" /><h1>{t('payment.billing.checking')}</h1></>
        )}
        <button type="button" className="payment-primary" onClick={() => navigate('/my/plans', { replace: true })}>
          {t('payment.billing.backToPlans')}
        </button>
      </main>
    </div>
  )
}

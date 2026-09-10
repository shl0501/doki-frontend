import { useEffect, useRef, useState } from 'react'
import { useNavigate, useSearchParams } from 'react-router-dom'
import { paymentApi, type SubscriptionSummary } from '../../api/paymentApi'
import { Icon } from '../../components/Icon'
import { ScreenHeader } from '../../components/ScreenHeader'
import { pendingFlow } from '../../payments/pendingFlow'
import './PaymentPages.css'

export default function BillingReturnPage() {
  const navigate = useNavigate()
  const [params] = useSearchParams()
  const started = useRef(false)
  const [setup] = useState(() => pendingFlow.subscription())
  const billingKey = params.get('billingKey')
  const code = params.get('code')
  const [subscription, setSubscription] = useState<SubscriptionSummary | null>(null)
  const [error, setError] = useState<string | null>(() => {
    if (code) return params.get('message') ?? '결제수단 등록이 완료되지 않았습니다.'
    if (!setup || !billingKey) return '등록 정보를 찾을 수 없습니다. 멤버십 화면에서 다시 시도해 주세요.'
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
      .catch((cause) => setError(cause instanceof Error ? cause.message : '멤버십을 시작하지 못했습니다.'))
  }, [billingKey, code, setup])

  return (
    <div className="payment-page">
      <ScreenHeader title="멤버십 결과" onBack={() => navigate('/my/plans', { replace: true })} />
      <main className="payment-result">
        {error ? (
          <>
            <span className="payment-result__icon is-error"><Icon name="priority_high" size={30} bold /></span>
            <h1>멤버십을 시작하지 못했어요</h1>
            <p>{error}</p>
          </>
        ) : subscription ? (
          <>
            <span className="payment-result__icon is-success"><Icon name="check" size={30} bold /></span>
            <h1>{subscription.plan_name} 멤버십을 시작했어요</h1>
            <p>등록한 결제수단으로 매월 자동 결제됩니다.</p>
          </>
        ) : (
          <><div className="spinner" /><h1>멤버십을 확인하고 있어요</h1></>
        )}
        <button type="button" className="payment-primary" onClick={() => navigate('/my/plans', { replace: true })}>
          멤버십으로 돌아가기
        </button>
      </main>
    </div>
  )
}

import { useEffect, useRef, useState } from 'react'
import { useNavigate, useSearchParams } from 'react-router-dom'
import { paymentApi, type PaymentCompletion } from '../../api/paymentApi'
import { Icon } from '../../components/Icon'
import { ScreenHeader } from '../../components/ScreenHeader'
import { pendingFlow } from '../../payments/pendingFlow'
import { preregisterOffer } from '../../domain/preregisterOffer'
import { useLocale } from '../../i18n/LocaleProvider'
import { displayText } from '../../i18n/locale'
import { formatCurrency } from '../../domain/money'
import { PORTONE_PAYMENT_CHANNEL_TYPE } from '../../config/env'
import './PaymentPages.css'

type ReturnState =
  | { kind: 'checking' }
  | { kind: 'done'; payment: PaymentCompletion }
  | { kind: 'error'; message: string }

export default function PaymentReturnPage() {
  const { locale, t } = useLocale()
  const navigate = useNavigate()
  const [params] = useSearchParams()
  const started = useRef(false)
  const paymentId = params.get('paymentId')
  const portOneCode = params.get('code')
  const [state, setState] = useState<ReturnState>(() => {
    if (!paymentId) return { kind: 'error', message: t('payment.result.missingId') }
    if (portOneCode) return { kind: 'error', message: params.get('message') ?? t('payment.result.notCompleted') }
    return { kind: 'checking' }
  })

  useEffect(() => {
    if (started.current) return
    started.current = true
    if (!paymentId || portOneCode) return

    const controller = new AbortController()
    void paymentApi
      .complete(paymentId, controller.signal)
      .then((payment) => {
        if (payment.status === 'paid') {
        pendingFlow.clearPayment(paymentId)
        // 특가 상품을 샀다면 그 선택은 끝났다. 상시 상품을 샀어도 지워서 손해 볼 일은 없다 —
        // 결제창까지 다녀온 사람에게 특가 결제 화면을 다시 띄우지 않는다.
        preregisterOffer.clearClaim()
      }
        setState({ kind: 'done', payment })
      })
      .catch((error) => {
        if (!controller.signal.aborted) {
          setState({
            kind: 'error',
            message: error instanceof Error ? error.message : t('payment.result.checkFailed'),
          })
        }
      })
    return () => controller.abort()
  }, [paymentId, portOneCode, t])

  const retry = async () => {
    if (!paymentId) return
    setState({ kind: 'checking' })
    try {
      const payment = await paymentApi.complete(paymentId)
      if (payment.status === 'paid') {
        pendingFlow.clearPayment(paymentId)
        // 특가 상품을 샀다면 그 선택은 끝났다. 상시 상품을 샀어도 지워서 손해 볼 일은 없다 —
        // 결제창까지 다녀온 사람에게 특가 결제 화면을 다시 띄우지 않는다.
        preregisterOffer.clearClaim()
      }
      setState({ kind: 'done', payment })
    } catch (error) {
      setState({
        kind: 'error',
        message: error instanceof Error ? error.message : t('payment.result.checkFailed'),
      })
    }
  }

  const paid = state.kind === 'done' && state.payment.status === 'paid'
  const pending = state.kind === 'done' && state.payment.status === 'pending'
  const testCardPayment = (PORTONE_PAYMENT_CHANNEL_TYPE === 'TEST'
    || (!PORTONE_PAYMENT_CHANNEL_TYPE && window.location.hostname === 'dev.dokilabs.com'))
    && state.kind === 'done' && state.payment.currency === 'KRW'

  return (
    <div className="payment-page">
      <ScreenHeader title={t('payment.result.title')} onBack={() => navigate('/my', { replace: true })} />
      <main className="payment-result">
        {state.kind === 'checking' ? (
          <>
            <div className="spinner" />
            <h1>{t('payment.result.checking')}</h1>
            <p>{t('payment.result.checkingNote')}</p>
          </>
        ) : state.kind === 'error' ? (
          <>
            <span className="payment-result__icon is-error">
              <Icon name="priority_high" size={30} bold />
            </span>
            <h1>{t('payment.result.failedTitle')}</h1>
            <p>{state.message}</p>
            {paymentId && (
              <button type="button" className="payment-primary" onClick={() => void retry()}>
                {t('payment.result.recheck')}
              </button>
            )}
          </>
        ) : (
          <>
            <span className={`payment-result__icon${paid ? ' is-success' : pending ? ' is-pending' : ' is-error'}`}>
              <Icon name={paid ? 'check' : pending ? 'schedule' : 'priority_high'} size={30} bold />
            </span>
            <h1>{t(paid ? 'payment.result.paidTitle' : pending ? 'payment.result.pendingTitle' : 'payment.result.unpaidTitle')}</h1>
            <p>{state.payment.message ?? t(paid ? 'payment.result.paidNote' : 'payment.result.retryNote')}</p>
            {testCardPayment && paid && (
              <p className="payment-result__test-notice" role="status">
                {t('payment.result.testNotice')}
              </p>
            )}
            <dl className="payment-summary">
              <div><dt>{t('payment.product')}</dt><dd>{displayText(t, state.payment.order_name)}</dd></div>
              <div><dt>{t('payment.amount')}</dt><dd>{formatCurrency(state.payment.amount, state.payment.currency, locale)}</dd></div>
              <div><dt>{t('payment.result.orderId')}</dt><dd>{state.payment.payment_id}</dd></div>
            </dl>
            {pending && (
              <button type="button" className="payment-secondary" onClick={() => void retry()}>
                {t('payment.result.recheck')}
              </button>
            )}
          </>
        )}
        <button type="button" className="payment-primary" onClick={() => navigate('/my', { replace: true })}>
          {t('payment.result.backToMy')}
        </button>
        <button type="button" className="payment-link" onClick={() => navigate('/my/payments', { replace: true })}>
          {t('payment.result.viewHistory')}
        </button>
      </main>
    </div>
  )
}

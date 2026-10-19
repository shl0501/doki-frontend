import { useEffect, useRef, useState } from 'react'
import { useNavigate, useSearchParams } from 'react-router-dom'
import { paymentApi, type PaymentCompletion } from '../../api/paymentApi'
import { Icon } from '../../components/Icon'
import { ScreenHeader } from '../../components/ScreenHeader'
import { pendingFlow } from '../../payments/pendingFlow'
import { preregisterOffer } from '../../domain/preregisterOffer'
import { useLocale } from '../../i18n/LocaleProvider'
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
    if (!paymentId) return { kind: 'error', message: t('결제 번호가 없어 결과를 확인할 수 없습니다.') }
    if (portOneCode) return { kind: 'error', message: params.get('message') ?? t('결제가 완료되지 않았습니다.') }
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
            message: error instanceof Error ? error.message : t('결제 결과를 확인하지 못했습니다.'),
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
        message: error instanceof Error ? error.message : t('결제 결과를 확인하지 못했습니다.'),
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
      <ScreenHeader title={t('결제 결과')} onBack={() => navigate('/my', { replace: true })} />
      <main className="payment-result">
        {state.kind === 'checking' ? (
          <>
            <div className="spinner" />
            <h1>{t('결제를 확인하고 있어요')}</h1>
            <p>{t('창을 닫거나 새로고침하지 않아도 곧 결과가 표시됩니다.')}</p>
          </>
        ) : state.kind === 'error' ? (
          <>
            <span className="payment-result__icon is-error">
              <Icon name="priority_high" size={30} bold />
            </span>
            <h1>{t('결제를 확인하지 못했어요')}</h1>
            <p>{state.message}</p>
            {paymentId && (
              <button type="button" className="payment-primary" onClick={() => void retry()}>
                {t('다시 확인하기')}
              </button>
            )}
          </>
        ) : (
          <>
            <span className={`payment-result__icon${paid ? ' is-success' : pending ? ' is-pending' : ' is-error'}`}>
              <Icon name={paid ? 'check' : pending ? 'schedule' : 'priority_high'} size={30} bold />
            </span>
            <h1>{t(paid ? '결제가 완료됐어요' : pending ? '결제를 확인 중이에요' : '결제가 완료되지 않았어요')}</h1>
            <p>{state.payment.message ?? t(paid ? '구매한 크레딧을 바로 사용할 수 있어요.' : '잠시 후 다시 확인해 주세요.')}</p>
            {testCardPayment && paid && (
              <p className="payment-result__test-notice" role="status">
                {t('개발 사이트의 테스트 결제입니다. KG이니시스에서 카드 결제를 자동 취소하므로 취소 안내가 올 수 있습니다. 실결제는 dokilabs.com에서 진행해 주세요.')}
              </p>
            )}
            <dl className="payment-summary">
              <div><dt>{t('상품')}</dt><dd>{t(state.payment.order_name)}</dd></div>
              <div><dt>{t('결제 금액')}</dt><dd>{formatCurrency(state.payment.amount, state.payment.currency, locale)}</dd></div>
              <div><dt>{t('주문번호')}</dt><dd>{state.payment.payment_id}</dd></div>
            </dl>
            {pending && (
              <button type="button" className="payment-secondary" onClick={() => void retry()}>
                {t('다시 확인하기')}
              </button>
            )}
          </>
        )}
        <button type="button" className="payment-primary" onClick={() => navigate('/my', { replace: true })}>
          {t('MY로 돌아가기')}
        </button>
        <button type="button" className="payment-link" onClick={() => navigate('/my/payments', { replace: true })}>
          {t('결제 내역 보기')}
        </button>
      </main>
    </div>
  )
}

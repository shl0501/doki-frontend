import { useCallback, useEffect, useState } from 'react'
import { paymentApi, type PaymentHistoryItem } from '../../api/paymentApi'
import { ConfirmDialog } from '../../components/ConfirmDialog'
import { Icon } from '../../components/Icon'
import { ScreenHeader } from '../../components/ScreenHeader'
import './PaymentPages.css'

const STATUS_LABEL: Record<PaymentHistoryItem['status'], string> = {
  paid: '결제 완료',
  pending: '확인 중',
  failed: '결제 실패',
  cancelled: '결제 취소',
  refunded: '환불 완료',
}

function dateLabel(value: string): string {
  const date = new Date(value)
  if (Number.isNaN(date.getTime())) return value
  return new Intl.DateTimeFormat('ko-KR', { dateStyle: 'medium', timeStyle: 'short' }).format(date)
}

export default function PaymentHistoryPage() {
  const [items, setItems] = useState<PaymentHistoryItem[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [refundTarget, setRefundTarget] = useState<PaymentHistoryItem | null>(null)
  const [refunding, setRefunding] = useState(false)

  const reload = useCallback(async () => {
    setLoading(true)
    try {
      setItems(await paymentApi.history())
      setError(null)
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : '결제 내역을 불러오지 못했습니다.')
    } finally {
      setLoading(false)
    }
  }, [])

  useEffect(() => {
    const controller = new AbortController()
    void paymentApi
      .history(controller.signal)
      .then((result) => {
        setItems(result)
        setError(null)
      })
      .catch((cause) => {
        if (!controller.signal.aborted) setError(cause instanceof Error ? cause.message : '결제 내역을 불러오지 못했습니다.')
      })
      .finally(() => {
        if (!controller.signal.aborted) setLoading(false)
      })
    return () => controller.abort()
  }, [])

  const refund = async () => {
    if (!refundTarget || refunding) return
    setRefunding(true)
    try {
      const updated = await paymentApi.requestRefund(refundTarget.payment_id)
      setItems((current) => current.map((item) => item.payment_id === updated.payment_id ? updated : item))
      setRefundTarget(null)
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : '환불을 신청하지 못했습니다.')
      setRefundTarget(null)
    } finally {
      setRefunding(false)
    }
  }

  return (
    <div className="payment-page">
      <ScreenHeader title="결제 내역" />
      <main className="payment-history">
        <div className="payment-history__notice">
          <Icon name="info" size={18} />
          <p>미사용 크레딧은 결제 상세에서 환불을 신청할 수 있어요.</p>
        </div>

        {loading ? (
          <div className="payment-history__state"><div className="spinner" /></div>
        ) : error && items.length === 0 ? (
          <div className="payment-history__state">
            <p>{error}</p>
            <button type="button" className="payment-secondary" onClick={() => void reload()}>
              다시 불러오기
            </button>
          </div>
        ) : items.length === 0 ? (
          <div className="payment-history__state">
            <Icon name="receipt_long" size={32} color="var(--secondary-text)" />
            <strong>아직 결제 내역이 없어요</strong>
          </div>
        ) : (
          <div className="payment-history__list">
            {items.map((item) => (
              <article key={item.payment_id} className="payment-history__item">
                <div className="payment-history__item-head">
                  <div>
                    <strong>{item.order_name}</strong>
                    <time>{dateLabel(item.paid_at ?? item.created_at)}</time>
                  </div>
                  <span className={`payment-status is-${item.status}`}>{STATUS_LABEL[item.status]}</span>
                </div>
                <div className="payment-history__item-foot">
                  <b>{item.amount.toLocaleString('ko-KR')}원</b>
                  {item.refundable && item.status === 'paid' && (
                    <button type="button" onClick={() => setRefundTarget(item)}>환불 신청</button>
                  )}
                </div>
                <small>주문번호 {item.payment_id}</small>
              </article>
            ))}
          </div>
        )}

        {error && items.length > 0 && <p className="payment-inline-error" role="alert">{error}</p>}
      </main>

      <ConfirmDialog
        open={refundTarget !== null}
        title="환불을 신청할까요?"
        message="사용한 크레딧이 있으면 환불 금액이 달라질 수 있어요. 접수 후 원 결제수단으로 처리됩니다."
        actions={[
          { label: refunding ? '처리 중…' : '환불 신청', destructive: true, onClick: () => void refund() },
          { label: '취소', cancel: true, onClick: () => setRefundTarget(null) },
        ]}
      />
    </div>
  )
}

import { useCallback, useEffect, useState } from 'react'
import { paymentApi, type PaymentHistoryItem } from '../../api/paymentApi'
import { Icon } from '../../components/Icon'
import { ScreenHeader } from '../../components/ScreenHeader'
import { useLocale } from '../../i18n/LocaleProvider'
import './PaymentPages.css'

function transactionLabel(value: string | null, t: (key: string) => string): string {
  switch ((value ?? '').toLowerCase()) {
    case 'purchase': return t('recharge.title')
    case 'refund': return t('payment.tx.cancel')
    case 'call': return t('payment.tx.call')
    case 'message': return t('payment.tx.message')
    case '충전': return t('recharge.title')
    case '환불': return t('payment.tx.refund')
    default: return value || t('payment.tx.other')
  }
}

function formatDate(value: string | null, locale: string): string {
  if (!value) return '-'
  const date = new Date(value)
  if (Number.isNaN(date.getTime())) return '-'
  return new Intl.DateTimeFormat(locale, {
    dateStyle: 'medium',
    timeStyle: 'short',
  }).format(date)
}

export default function PaymentHistoryPage() {
  const { locale, t } = useLocale()
  const [items, setItems] = useState<PaymentHistoryItem[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)

  const reload = useCallback(async () => {
    setLoading(true)
    try {
      setItems(await paymentApi.history())
      setError(null)
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : t('payment.historyLoadFailed'))
    } finally {
      setLoading(false)
    }
  }, [t])

  useEffect(() => {
    const controller = new AbortController()
    void paymentApi
      .history(controller.signal)
      .then((result) => {
        setItems(result)
        setError(null)
      })
      .catch((cause) => {
        if (!controller.signal.aborted) setError(cause instanceof Error ? cause.message : t('payment.historyLoadFailed'))
      })
      .finally(() => {
        if (!controller.signal.aborted) setLoading(false)
      })
    return () => controller.abort()
  }, [t])

  return (
    <div className="payment-page">
      <ScreenHeader title={t('payment.history')} />
      <main className="payment-history">
        {/* 포인트충전 입점조건: 충전·사용 내역과 함께 잔여 크레딧이 보여야 한다. 가장 최근 내역의 거래 후 잔액이 지금 잔액이다. */}
        {items[0]?.balance_after != null && (
          <div className="payment-history__balance">
            <span>{t('payment.remainingCredits')}</span>
            <b>{items[0].balance_after.toLocaleString(locale)} {t('common.credit')}</b>
          </div>
        )}

        <div className="payment-history__notice">
          <Icon name="info" size={18} />
          <p>{t('payment.historyNote')}</p>
        </div>

        {loading ? (
          <div className="payment-history__state"><div className="spinner" /></div>
        ) : error && items.length === 0 ? (
          <div className="payment-history__state">
            <p>{error}</p>
            <button type="button" className="payment-secondary" onClick={() => void reload()}>
              {t('common.reload')}
            </button>
          </div>
        ) : items.length === 0 ? (
          <div className="payment-history__state">
            <Icon name="receipt_long" size={32} color="var(--secondary-text)" />
            <strong>{t('payment.historyEmpty')}</strong>
          </div>
        ) : (
          <div className="payment-history__list">
            {items.map((item) => {
              const amount = item.change_amount ?? 0
              return (
              <article key={item.id} className="payment-history__item">
                <div className="payment-history__item-head">
                  <div>
                    <strong>{transactionLabel(item.transaction_type, t)}</strong>
                    {item.description && <span className="payment-history__desc">{item.description}</span>}
                    <time>{t('payment.entryId', { id: item.id })}</time>
                  </div>
                  <span className={`payment-status ${amount >= 0 ? 'is-paid' : 'is-cancelled'}`}>
                    {t(amount >= 0 ? 'payment.earned' : 'payment.spent')}
                  </span>
                </div>
                <div className="payment-history__item-foot">
                  <b>{amount > 0 ? '+' : ''}{amount.toLocaleString(locale)} {t('common.credit')}</b>
                  {item.balance_after != null && (
                    <span className="payment-history__after">
                      {t('payment.remaining')} {item.balance_after.toLocaleString(locale)} {t('common.credit')}
                    </span>
                  )}
                  <small>
                    {formatDate(item.created_at, locale)}
                    {/* 유효기간은 크레딧이 들어온 내역에만 붙는다. 쓴 내역에 "없음"이 붙으면 뜻이 없다. */}
                    {amount > 0 && <> · {t('payment.expiresAt')} {item.expires_at ? formatDate(item.expires_at, locale) : t('payment.none')}</>}
                  </small>
                </div>
              </article>
              )
            })}
          </div>
        )}

        {error && items.length > 0 && <p className="payment-inline-error" role="alert">{error}</p>}
      </main>
    </div>
  )
}

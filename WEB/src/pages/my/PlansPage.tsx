import { useEffect, useMemo, useState } from 'react'
import { paymentApi, type SubscriptionSummary } from '../../api/paymentApi'
import { consentApi } from '../../api/consentApi'
import { ConfirmDialog } from '../../components/ConfirmDialog'
import { Icon } from '../../components/Icon'
import { ScreenHeader } from '../../components/ScreenHeader'
import { TermsDocumentSheet } from '../../components/TermsDocumentSheet'
import { buildSubscriptionPlans, serverPlanName, type SubscriptionPlan } from '../../config/sampleData'
import { PAYMENT_CONSENTS, type TermsDocumentId } from '../../domain/termsDocuments'
import { pendingFlow } from '../../payments/pendingFlow'
import { requestSubscriptionBillingKey } from '../../payments/portOneClient'
import { useRemoteConfigStore } from '../../stores/remoteConfigStore'
import { useLocale } from '../../i18n/LocaleProvider'
import { formatCurrency } from '../../domain/money'
import './PlansPage.css'

/**
 * 멤버십 플랜. iOS `PlansView` 대응.
 *
 * 웹 정기결제는 포트원 빌링키 발급창을 사용한다. 카드정보는 PG 창이 받고,
 * 발급된 빌링키를 서버에 넘겨 첫 결제·다음 결제 예약을 확정한다.
 * 액센트는 각 플랜의 `hue` 로 만든다 — SwiftUI `Color(hue:saturation:brightness:)` 를
 * hsl 로 옮긴 것이라 색이 그대로 이어진다.
 */
function accentColor(plan: SubscriptionPlan): string {
  if (plan.id === 'free') return 'var(--secondary-text)'
  // Color(hue: h, saturation: 0.6, brightness: 0.68) 근사.
  return `hsl(${plan.hue * 360} 60% 47%)`
}

export default function PlansPage() {
  const { locale, t } = useLocale()
  const [selectedPlanId, setSelectedPlanId] = useState('premium')
  const [subscription, setSubscription] = useState<SubscriptionSummary | null>(null)
  const [agreedDocuments, setAgreedDocuments] = useState<Set<TermsDocumentId>>(() => new Set())
  const agreed = PAYMENT_CONSENTS.every(([, document]) => agreedDocuments.has(document))
  const [presentedDocument, setPresentedDocument] = useState<TermsDocumentId | null>(null)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [success, setSuccess] = useState(false)
  const [showsCancel, setShowsCancel] = useState(false)

  // 가격·크레딧은 서버 app_config(price.*)가 원본 — 없으면 ₩0/0 으로 보인다(iOS 동일).
  const configValues = useRemoteConfigStore((state) => state.values)
  const subscriptionPlans = useMemo(() => buildSubscriptionPlans(configValues), [configValues])

  const selected = useMemo(
    () => subscriptionPlans.find((plan) => plan.id === selectedPlanId) ?? subscriptionPlans[0],
    [subscriptionPlans, selectedPlanId],
  )
  const currentPlanId = subscription?.status === 'active' || subscription?.status === 'cancel_pending'
    ? subscription.plan_id
    : 'free'
  const isCurrent = selectedPlanId === currentPlanId
  const cancellationPending = isCurrent && subscription?.status === 'cancel_pending'

  useEffect(() => {
    const controller = new AbortController()
    void paymentApi
      .subscription(controller.signal)
      .then((value) => {
        setSubscription(value)
        if (value?.plan_id) setSelectedPlanId(value.plan_id)
      })
      .catch(() => {
        // 백엔드 기능 배포 전·일시 오류에는 무료 플랜 화면을 유지한다.
      })
    return () => controller.abort()
  }, [])

  const startSubscription = async () => {
    if (!selected || selected.id === 'free' || !agreed || busy) return
    if (selected.priceWon <= 0) {
      setError(t('plans.priceLoadFailed'))
      return
    }
    setBusy(true)
    setError(null)
    try {
      const setup = await paymentApi.createSubscriptionSetup(selected.id)
      await consentApi.recordAction('subscription', setup.issue_id)
      pendingFlow.saveSubscription(setup)
      const result = await requestSubscriptionBillingKey(setup)
      if (result === 'redirected') return
      const active = await paymentApi.activateSubscription(setup.issue_id, result.billingKey)
      pendingFlow.clearSubscription()
      setSubscription(active)
      setSelectedPlanId(active.plan_id)
      setSuccess(true)
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : t('plans.startFailed'))
    } finally {
      setBusy(false)
    }
  }

  const cancelSubscription = async () => {
    if (busy) return
    setShowsCancel(false)
    setBusy(true)
    setError(null)
    try {
      setSubscription(await paymentApi.cancelSubscription())
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : t('plans.cancelFailed'))
    } finally {
      setBusy(false)
    }
  }

  return (
    <div className="plans">
      <ScreenHeader title={t('plans.title')} />

      <div className="plans__body">
        <div className="plans__intro">
          <h2>
            {t('plans.headlineLine1')}
            <br />
            {t('plans.headlineLine2')}
          </h2>
          <p>{t('plans.subtitle')}</p>
        </div>

        {subscription && subscription.status !== 'cancelled' && (
          <div className="plans__current-summary">
            <div>
              <span>{t('plans.currentMembership')}</span>
              <strong>{serverPlanName(t, subscription.plan_name)}</strong>
            </div>
            <div>
              <span>{t(subscription.status === 'cancel_pending' ? 'plans.endsOn' : 'plans.nextBillingDate')}</span>
              <strong>{subscription.next_payment_at ? new Date(subscription.next_payment_at).toLocaleDateString(locale) : '-'}</strong>
            </div>
          </div>
        )}

        {subscriptionPlans.map((plan) => {
          const isSelected = plan.id === selectedPlanId
          const accent = accentColor(plan)
          return (
            <button
              key={plan.id}
              type="button"
              className={`plan-card${isSelected ? ' is-selected' : ''}`}
              style={{ '--accent': accent } as React.CSSProperties}
              disabled={plan.id !== 'free' && plan.priceWon <= 0}
              onClick={() => setSelectedPlanId(plan.id)}
            >
              <div className="plan-card__head">
                <span className="plan-card__name">{t(plan.name)}</span>
                {plan.badge && <span className="plan-card__badge">{t(plan.badge)}</span>}
                <div className="spacer" />
                <Icon
                  name={isSelected ? 'check_circle' : 'radio_button_unchecked'}
                  size={22}
                  filled={isSelected}
                  color={isSelected ? accent : 'var(--border)'}
                />
              </div>

              <div className="plan-card__price-row">
                <span className="plan-card__price">
                  {plan.id !== 'free' && plan.priceWon <= 0
                    ? t('payment.pricePending')
                    : formatCurrency(plan.priceWon, plan.currency, locale)}
                </span>
                {plan.periodLabel && <span className="plan-card__period">{t(plan.periodLabel)}</span>}
                <div className="spacer" />
                <span className="plan-card__credits">
                  <Icon name="bolt" size={11} filled bold />
                  {t('common.daily')} {plan.dailyCredits}
                </span>
              </div>

              <p className="plan-card__tagline">{t(plan.tagline)}</p>

              <div className="plan-card__divider" />

              <ul className="plan-card__features">
                {plan.features.map((feature) => (
                  <li key={feature.key}>
                    <Icon name="check" size={11} bold color={accent} />
                    {t(feature.key, feature.params)}
                  </li>
                ))}
              </ul>

              {plan.id === currentPlanId && <span className="plan-card__current">{t('plans.currentBadge')}</span>}
            </button>
          )
        })}

        <section className="plans__consents" aria-label={t('payment.consentTitle')}>
          <label className="plans__consent plans__consent--all">
            <input
              type="checkbox"
              checked={agreed}
              disabled={busy}
              onChange={(event) => setAgreedDocuments(
                event.target.checked
                  ? new Set(PAYMENT_CONSENTS.map(([, document]) => document))
                  : new Set(),
              )}
            />
            <span>{t('payment.consentAll')}</span>
          </label>
          {PAYMENT_CONSENTS.map(([label, document]) => (
            <div className="plans__consent-row" key={document}>
              <label className="plans__consent">
                <input
                  type="checkbox"
                  checked={agreedDocuments.has(document)}
                  disabled={busy}
                  onChange={(event) => setAgreedDocuments((current) => {
                    const next = new Set(current)
                    if (event.target.checked) next.add(document)
                    else next.delete(document)
                    return next
                  })}
                />
                <span><b>{t('terms.requiredTag')}</b> {t(label)}</span>
              </label>
              <button type="button" onClick={() => setPresentedDocument(document)}>{t('common.view')}</button>
            </div>
          ))}
        </section>
        <p className="plans__note">{t('plans.autoRenewNote')}</p>
        {error && <p className="plans__error" role="alert">{error}</p>}
      </div>

      <div className="plans__cta-bar">
        <button
          type="button"
          className="plans__cta"
          style={{ '--accent': accentColor(selected) } as React.CSSProperties}
          disabled={busy || cancellationPending || (isCurrent && selectedPlanId === 'free') || (!isCurrent && selectedPlanId !== 'free' && !agreed)}
          onClick={() => {
            if (isCurrent && currentPlanId !== 'free') setShowsCancel(true)
            else if (selectedPlanId === 'free' && currentPlanId !== 'free') setShowsCancel(true)
            else void startSubscription()
          }}
        >
          {busy
            ? t('common.processing')
            : cancellationPending
              ? t('plans.cancelScheduled')
            : isCurrent && currentPlanId !== 'free'
              ? t('plans.cancelMembership')
              : selectedPlanId === 'free' && currentPlanId !== 'free'
                ? t('plans.switchToFree')
                : isCurrent
                  ? t('plans.currentPlan')
                  : t('plans.startPlan', { plan: t(selected.name) })}
        </button>
      </div>

      <ConfirmDialog
        open={showsCancel}
        title={t('plans.cancelConfirmTitle')}
        message={t('plans.cancelConfirmMessage')}
        actions={[
          { label: t('plans.cancelAction'), destructive: true, onClick: () => void cancelSubscription() },
          { label: t('plans.keepUsing'), cancel: true, onClick: () => setShowsCancel(false) },
        ]}
      />
      <TermsDocumentSheet document={presentedDocument} onClose={() => setPresentedDocument(null)} />
      <ConfirmDialog
        open={success}
        title={t('plans.startedTitle')}
        message={t('plans.benefitsApplied', { plan: subscription ? serverPlanName(t, subscription.plan_name) : t(selected.name) })}
        actions={[{ label: t('common.confirm'), cancel: true, onClick: () => setSuccess(false) }]}
      />
    </div>
  )
}

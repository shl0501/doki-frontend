import { useEffect, useMemo, useState } from 'react'
import { paymentApi, type SubscriptionSummary } from '../../api/paymentApi'
import { ConfirmDialog } from '../../components/ConfirmDialog'
import { Icon } from '../../components/Icon'
import { ScreenHeader } from '../../components/ScreenHeader'
import { buildSubscriptionPlans, type SubscriptionPlan } from '../../config/sampleData'
import { pendingFlow } from '../../payments/pendingFlow'
import { requestSubscriptionBillingKey } from '../../payments/portOneClient'
import { useRemoteConfigStore } from '../../stores/remoteConfigStore'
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
  const [selectedPlanId, setSelectedPlanId] = useState('premium')
  const [subscription, setSubscription] = useState<SubscriptionSummary | null>(null)
  const [agreed, setAgreed] = useState(false)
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
      setError('멤버십 가격 정보를 불러오지 못했습니다.')
      return
    }
    setBusy(true)
    setError(null)
    try {
      const setup = await paymentApi.createSubscriptionSetup(selected.id)
      pendingFlow.saveSubscription(setup)
      const result = await requestSubscriptionBillingKey(setup)
      if (result === 'redirected') return
      const active = await paymentApi.activateSubscription(setup.issue_id, result.billingKey)
      pendingFlow.clearSubscription()
      setSubscription(active)
      setSelectedPlanId(active.plan_id)
      setSuccess(true)
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : '멤버십을 시작하지 못했습니다.')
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
      setError(cause instanceof Error ? cause.message : '멤버십을 해지하지 못했습니다.')
    } finally {
      setBusy(false)
    }
  }

  return (
    <div className="plans">
      <ScreenHeader title="멤버십" />

      <div className="plans__body">
        <div className="plans__intro">
          <h2>
            매일 더 많은 크레딧,
            <br />
            무제한 영상통화까지
          </h2>
          <p>플랜을 올릴수록 출석 크레딧과 혜택이 커져요</p>
        </div>

        {subscription && subscription.status !== 'cancelled' && (
          <div className="plans__current-summary">
            <div>
              <span>현재 멤버십</span>
              <strong>{subscription.plan_name}</strong>
            </div>
            <div>
              <span>{subscription.status === 'cancel_pending' ? '종료 예정' : '다음 결제일'}</span>
              <strong>{subscription.next_payment_at ? new Date(subscription.next_payment_at).toLocaleDateString('ko-KR') : '-'}</strong>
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
                <span className="plan-card__name">{plan.name}</span>
                {plan.badge && <span className="plan-card__badge">{plan.badge}</span>}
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
                  {plan.id !== 'free' && plan.priceWon <= 0 ? '가격 준비 중' : plan.priceLabel}
                </span>
                {plan.periodLabel && <span className="plan-card__period">{plan.periodLabel}</span>}
                <div className="spacer" />
                <span className="plan-card__credits">
                  <Icon name="bolt" size={11} filled bold />
                  매일 {plan.dailyCredits}
                </span>
              </div>

              <p className="plan-card__tagline">{plan.tagline}</p>

              <div className="plan-card__divider" />

              <ul className="plan-card__features">
                {plan.features.map((feature) => (
                  <li key={feature}>
                    <Icon name="check" size={11} bold color={accent} />
                    {feature}
                  </li>
                ))}
              </ul>

              {plan.id === currentPlanId && <span className="plan-card__current">현재 이용 중</span>}
            </button>
          )
        })}

        <label className="plans__consent">
          <input type="checkbox" checked={agreed} disabled={busy} onChange={(event) => setAgreed(event.target.checked)} />
          <span><b>(필수)</b> 매월 자동결제와 멤버십 이용·해지 조건을 확인했습니다.</span>
        </label>
        <p className="plans__note">등록한 결제수단으로 매월 자동 결제됩니다. 다음 결제 전 언제든 해지할 수 있어요.</p>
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
            ? '처리 중…'
            : cancellationPending
              ? '해지 예약됨'
            : isCurrent && currentPlanId !== 'free'
              ? '멤버십 해지하기'
              : selectedPlanId === 'free' && currentPlanId !== 'free'
                ? '무료 플랜으로 변경'
                : isCurrent
                  ? '현재 이용 중인 플랜'
                  : `${selected.name} 시작하기`}
        </button>
      </div>

      <ConfirmDialog
        open={showsCancel}
        title="멤버십을 해지할까요?"
        message="다음 결제일부터 청구되지 않으며, 이미 결제한 이용 기간까지는 혜택을 사용할 수 있어요."
        actions={[
          { label: '해지하기', destructive: true, onClick: () => void cancelSubscription() },
          { label: '계속 이용', cancel: true, onClick: () => setShowsCancel(false) },
        ]}
      />
      <ConfirmDialog
        open={success}
        title="멤버십을 시작했어요"
        message={`${subscription?.plan_name ?? selected.name} 혜택이 적용되었습니다.`}
        actions={[{ label: '확인', cancel: true, onClick: () => setSuccess(false) }]}
      />
    </div>
  )
}

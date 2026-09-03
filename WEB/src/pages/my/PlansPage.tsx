import { useMemo, useState } from 'react'
import { Icon } from '../../components/Icon'
import { ScreenHeader } from '../../components/ScreenHeader'
import { buildSubscriptionPlans, type SubscriptionPlan } from '../../config/sampleData'
import { useRemoteConfigStore } from '../../stores/remoteConfigStore'
import './PlansPage.css'

/**
 * 멤버십 플랜. iOS `PlansView` 대응.
 *
 * 결제가 아직 붙지 않아 '시작하기'는 현재 플랜 표시만 바꾼다(iOS 와 같다).
 * 액센트는 각 플랜의 `hue` 로 만든다 — SwiftUI `Color(hue:saturation:brightness:)` 를
 * hsl 로 옮긴 것이라 색이 그대로 이어진다.
 */
function accentColor(plan: SubscriptionPlan): string {
  if (plan.id === 'free') return 'var(--secondary-text)'
  // Color(hue: h, saturation: 0.6, brightness: 0.68) 근사.
  return `hsl(${plan.hue * 360} 60% 47%)`
}

export default function PlansPage() {
  const [currentPlanId, setCurrentPlanId] = useState('free')
  const [selectedPlanId, setSelectedPlanId] = useState('premium')

  // 가격·크레딧은 서버 app_config(price.*)가 원본 — 없으면 ₩0/0 으로 보인다(iOS 동일).
  const configValues = useRemoteConfigStore((state) => state.values)
  const subscriptionPlans = useMemo(() => buildSubscriptionPlans(configValues), [configValues])

  const selected = useMemo(
    () => subscriptionPlans.find((plan) => plan.id === selectedPlanId) ?? subscriptionPlans[0],
    [subscriptionPlans, selectedPlanId],
  )
  const isCurrent = selectedPlanId === currentPlanId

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

        {subscriptionPlans.map((plan) => {
          const isSelected = plan.id === selectedPlanId
          const accent = accentColor(plan)
          return (
            <button
              key={plan.id}
              type="button"
              className={`plan-card${isSelected ? ' is-selected' : ''}`}
              style={{ '--accent': accent } as React.CSSProperties}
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
                <span className="plan-card__price">{plan.priceLabel}</span>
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

        <p className="plans__note">
          구독은 언제든 해지할 수 있어요. 결제는 App Store 계정으로 청구됩니다.
        </p>
      </div>

      <div className="plans__cta-bar">
        <button
          type="button"
          className="plans__cta"
          style={{ '--accent': accentColor(selected) } as React.CSSProperties}
          disabled={isCurrent}
          onClick={() => setCurrentPlanId(selectedPlanId)}
        >
          {isCurrent ? '현재 이용 중인 플랜' : `${selected.name} 시작하기`}
        </button>
      </div>
    </div>
  )
}

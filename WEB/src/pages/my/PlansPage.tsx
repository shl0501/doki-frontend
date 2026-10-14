import { useEffect, useMemo, useState } from 'react'
import { paymentApi, type SubscriptionSummary } from '../../api/paymentApi'
import { consentApi } from '../../api/consentApi'
import { ConfirmDialog } from '../../components/ConfirmDialog'
import { Icon } from '../../components/Icon'
import { ScreenHeader } from '../../components/ScreenHeader'
import { TermsDocumentSheet } from '../../components/TermsDocumentSheet'
import { buildSubscriptionPlans, type SubscriptionPlan } from '../../config/sampleData'
import type { TermsDocumentId } from '../../domain/termsDocuments'
import { pendingFlow } from '../../payments/pendingFlow'
import { requestSubscriptionBillingKey } from '../../payments/portOneClient'
import { useRemoteConfigStore } from '../../stores/remoteConfigStore'
import { useLocale } from '../../i18n/LocaleProvider'
import { formatCurrency } from '../../domain/money'
import './PlansPage.css'

const SUBSCRIPTION_CONSENTS = [
  ['결제 서비스 이용약관', 'paymentTerms'],
  ['개인정보 수집 및 이용 동의', 'paymentPrivacyConsent'],
  ['개인정보 제3자 제공 동의', 'paymentThirdParty'],
] as const satisfies readonly (readonly [string, TermsDocumentId])[]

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

function planFeatureLabel(feature: string, locale: string, t: (key: string) => string): string {
  if (locale === 'ko-KR') return feature
  const patterns: Array<[RegExp, (value: string) => string]> = [
    [/^출석 크레딧 매일 (.+)$/, (value) => `Daily attendance credits: ${value}`],
    [/^영상통화 미리보기 (.+)분$/, (value) => `${value}-minute video call preview`],
    [/^채팅 하루 (.+)메시지$/, (value) => `${value} chat messages per day`],
    [/^기본 캐릭터 (.+)명$/, (value) => `${value} standard characters`],
    [/^가입 보너스 \+(.+)$/, (value) => `Sign-up bonus +${value}`],
    [/^영상통화 하루 (.+)분$/, (value) => `${value} minutes of video calls per day`],
    [/^월 보너스 \+(.+)$/, (value) => `Monthly bonus +${value}`],
  ]
  for (const [pattern, format] of patterns) {
    const match = feature.match(pattern)
    if (match) return format(match[1])
  }
  return t(feature)
}

export default function PlansPage() {
  const { locale, t } = useLocale()
  const [selectedPlanId, setSelectedPlanId] = useState('premium')
  const [subscription, setSubscription] = useState<SubscriptionSummary | null>(null)
  const [agreedDocuments, setAgreedDocuments] = useState<Set<TermsDocumentId>>(() => new Set())
  const agreed = SUBSCRIPTION_CONSENTS.every(([, document]) => agreedDocuments.has(document))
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
      setError(t('멤버십 가격 정보를 불러오지 못했습니다.'))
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
      setError(cause instanceof Error ? cause.message : t('멤버십을 시작하지 못했습니다.'))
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
      setError(cause instanceof Error ? cause.message : t('멤버십을 해지하지 못했습니다.'))
    } finally {
      setBusy(false)
    }
  }

  return (
    <div className="plans">
      <ScreenHeader title={t('멤버십')} />

      <div className="plans__body">
        <div className="plans__intro">
          <h2>
            {t('매일 더 많은 크레딧,')}
            <br />
            {t('무제한 영상통화까지')}
          </h2>
          <p>{t('플랜을 올릴수록 출석 크레딧과 혜택이 커져요')}</p>
        </div>

        {subscription && subscription.status !== 'cancelled' && (
          <div className="plans__current-summary">
            <div>
              <span>{t('현재 멤버십')}</span>
              <strong>{subscription.plan_name}</strong>
            </div>
            <div>
              <span>{t(subscription.status === 'cancel_pending' ? '종료 예정' : '다음 결제일')}</span>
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
                    ? t('가격 준비 중')
                    : formatCurrency(plan.priceWon, plan.currency, locale)}
                </span>
                {plan.periodLabel && <span className="plan-card__period">{t(plan.periodLabel)}</span>}
                <div className="spacer" />
                <span className="plan-card__credits">
                  <Icon name="bolt" size={11} filled bold />
                  {t('매일')} {plan.dailyCredits}
                </span>
              </div>

              <p className="plan-card__tagline">{t(plan.tagline)}</p>

              <div className="plan-card__divider" />

              <ul className="plan-card__features">
                {plan.features.map((feature) => (
                  <li key={feature}>
                    <Icon name="check" size={11} bold color={accent} />
                    {planFeatureLabel(feature, locale, t)}
                  </li>
                ))}
              </ul>

              {plan.id === currentPlanId && <span className="plan-card__current">{t('현재 이용 중')}</span>}
            </button>
          )
        })}

        <section className="plans__consents" aria-label={t('결제 필수 동의')}>
          <label className="plans__consent plans__consent--all">
            <input
              type="checkbox"
              checked={agreed}
              disabled={busy}
              onChange={(event) => setAgreedDocuments(
                event.target.checked
                  ? new Set(SUBSCRIPTION_CONSENTS.map(([, document]) => document))
                  : new Set(),
              )}
            />
            <span>{t('필수 항목 전체 동의')}</span>
          </label>
          {SUBSCRIPTION_CONSENTS.map(([label, document]) => (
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
                <span><b>{t('[필수]')}</b> {t(label)}</span>
              </label>
              <button type="button" onClick={() => setPresentedDocument(document)}>{t('보기')}</button>
            </div>
          ))}
        </section>
        <p className="plans__note">{t('등록한 결제수단으로 매월 자동 결제됩니다. 다음 결제 전 언제든 해지할 수 있어요.')}</p>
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
            ? t('처리 중…')
            : cancellationPending
              ? t('해지 예약됨')
            : isCurrent && currentPlanId !== 'free'
              ? t('멤버십 해지하기')
              : selectedPlanId === 'free' && currentPlanId !== 'free'
                ? t('무료 플랜으로 변경')
                : isCurrent
                  ? t('현재 이용 중인 플랜')
                  : locale === 'ko-KR' ? `${selected.name} 시작하기` : locale === 'ja-JP' ? `${t(selected.name)}を始める` : locale === 'hi-IN' ? `${t(selected.name)} शुरू करें` : locale === 'es-ES' ? `Comenzar ${t(selected.name)}` : `Start ${t(selected.name)}`}
        </button>
      </div>

      <ConfirmDialog
        open={showsCancel}
        title={t('멤버십을 해지할까요?')}
        message={t('다음 결제일부터 청구되지 않으며, 이미 결제한 이용 기간까지는 혜택을 사용할 수 있어요.')}
        actions={[
          { label: t('해지하기'), destructive: true, onClick: () => void cancelSubscription() },
          { label: t('계속 이용'), cancel: true, onClick: () => setShowsCancel(false) },
        ]}
      />
      <TermsDocumentSheet document={presentedDocument} onClose={() => setPresentedDocument(null)} />
      <ConfirmDialog
        open={success}
        title={t('멤버십을 시작했어요')}
        message={locale === 'ko-KR' ? `${subscription?.plan_name ?? selected.name} 혜택이 적용되었습니다.` : locale === 'ja-JP' ? `${t(subscription?.plan_name ?? selected.name)}の特典が適用されました。` : locale === 'hi-IN' ? `${t(subscription?.plan_name ?? selected.name)} के फायदे अब उपलब्ध हैं।` : locale === 'es-ES' ? `Los beneficios de ${t(subscription?.plan_name ?? selected.name)} ya están activos.` : `${t(subscription?.plan_name ?? selected.name)} benefits are now active.`}
        actions={[{ label: t('확인'), cancel: true, onClick: () => setSuccess(false) }]}
      />
    </div>
  )
}

import { useCallback, useEffect, useRef, useState } from 'react'
import { useNavigate, useSearchParams } from 'react-router-dom'
import { identityVerificationApi, type IdentityVerificationResult } from '../../api/identityVerificationApi'
import { consentApi } from '../../api/consentApi'
import { Icon } from '../../components/Icon'
import { ScreenHeader } from '../../components/ScreenHeader'
import { TermsDocumentSheet } from '../../components/TermsDocumentSheet'
import { useLocale } from '../../i18n/LocaleProvider'
import { pendingFlow } from '../../payments/pendingFlow'
import {
  createIdentityVerificationId,
  requestIdentityVerification,
} from '../../payments/portOneClient'
import { useAudienceStore } from '../../stores/audienceStore'
import { useAuthStore } from '../../stores/authStore'
import './PaymentPages.css'

type VerificationState =
  | { kind: 'idle' }
  | { kind: 'working' }
  | { kind: 'success'; result: IdentityVerificationResult }
  | { kind: 'error'; message: string }

function safeReturnTo(value: string | null): string {
  return value?.startsWith('/') && !value.startsWith('//') ? value : '/my'
}

export default function IdentityVerificationPage({ returning = false }: { returning?: boolean }) {
  const { locale, t } = useLocale()
  const navigate = useNavigate()
  const [params] = useSearchParams()
  const status = useAuthStore((state) => state.status)
  const [agreed, setAgreed] = useState(false)
  const [showsPrivacy, setShowsPrivacy] = useState(false)
  const redirectIdentityVerificationId = params.get('identityVerificationId')
  const redirectCode = params.get('code')
  const [state, setState] = useState<VerificationState>(() => {
    if (!returning) return { kind: 'idle' }
    if (redirectCode) {
      return { kind: 'error', message: params.get('message') ?? t('identity.notCompleted') }
    }
    if (!redirectIdentityVerificationId) {
      return { kind: 'error', message: t('identity.missingId') }
    }
    return { kind: 'working' }
  })
  const [existingVerification, setExistingVerification] = useState<IdentityVerificationResult | null>(null)
  const [checkingExisting, setCheckingExisting] = useState(!returning)
  const started = useRef(false)

  const returnTo = safeReturnTo(returning ? pendingFlow.identityReturnTo() : params.get('returnTo'))

  useEffect(() => {
    if (returning || status !== 'member') return
    const controller = new AbortController()
    void identityVerificationApi.me(controller.signal)
      .then((result) => setExistingVerification(result))
      .catch(() => { /* 조회 실패 시 기존 인증 화면에서 다시 시도할 수 있다. */ })
      .finally(() => { if (!controller.signal.aborted) setCheckingExisting(false) })
    return () => controller.abort()
  }, [returning, status])

  // 인증이 성공하면 흐림(ADULT 잠금)이 즉시 풀리게 알린다 — 돌아간 화면이 재조회 없이 반영한다.
  useEffect(() => {
    if (state.kind === 'success') useAudienceStore.getState().markAdultVerified()
  }, [state.kind])

  const complete = useCallback(async (identityVerificationId: string) => {
    try {
      const result = await identityVerificationApi.complete(identityVerificationId)
      if (!result.verified || !result.is_adult) {
        setState({ kind: 'error', message: t('identity.ageNotMet') })
        return
      }
      setState({ kind: 'success', result })
    } catch (error) {
      setState({
        kind: 'error',
        message: error instanceof Error ? error.message : t('identity.verifyFailed'),
      })
    }
  }, [t])

  useEffect(() => {
    if (!returning || redirectCode || !redirectIdentityVerificationId || started.current) return
    started.current = true
    const controller = new AbortController()
    void identityVerificationApi
      .complete(redirectIdentityVerificationId, controller.signal)
      .then((result) => {
        if (!result.verified || !result.is_adult) {
          setState({ kind: 'error', message: t('identity.ageNotMet') })
          return
        }
        setState({ kind: 'success', result })
      })
      .catch((error) => {
        if (!controller.signal.aborted) {
          setState({
            kind: 'error',
            message: error instanceof Error ? error.message : t('identity.verifyFailed'),
          })
        }
      })
    return () => controller.abort()
  }, [redirectCode, redirectIdentityVerificationId, returning, t])

  const start = async () => {
    if (!agreed || state.kind === 'working') return
    const identityVerificationId = createIdentityVerificationId()
    pendingFlow.saveIdentityReturnTo(returnTo)
    setState({ kind: 'working' })
    try {
      await consentApi.recordAction('identity_verification', identityVerificationId)
      const config = await identityVerificationApi.config()
      const result = await requestIdentityVerification(identityVerificationId, config)
      if (result === 'completed') await complete(identityVerificationId)
    } catch (error) {
      setState({
        kind: 'error',
        message: error instanceof Error ? error.message : t('identity.openFailed'),
      })
    }
  }

  const finish = () => {
    pendingFlow.clearIdentityReturnTo()
    navigate(returnTo, { replace: true })
  }

  if (status === 'guest') {
    return (
      <div className="payment-page">
        <ScreenHeader title={t('identity.title')} />
        <main className="payment-result">
          <span className="payment-result__icon"><Icon name="person" size={30} /></span>
          <h1>{t('identity.loginRequired')}</h1>
          <p>{t('identity.loginRequiredNote')}</p>
          <button type="button" className="payment-primary" onClick={() => navigate('/login')}>{t('common.loginAction')}</button>
        </main>
      </div>
    )
  }

  return (
    <div className="payment-page">
      <ScreenHeader title={t('identity.title')} />
      <main className="identity-page">
        {checkingExisting ? (
          <div className="identity-page__result" role="status">{t('identity.verifying')}</div>
        ) : existingVerification?.verified && state.kind === 'idle' ? (
          <div className="identity-page__result">
            <span className="payment-result__icon is-success"><Icon name="check" size={30} bold /></span>
            <h1>{t('identity.doneTitle')}</h1>
            <p>{t('identity.doneNote')}</p>
            <button type="button" className="payment-primary" onClick={finish}>{t('identity.continue')}</button>
          </div>
        ) : state.kind === 'success' ? (
          <div className="identity-page__result">
            <span className="payment-result__icon is-success"><Icon name="check" size={30} bold /></span>
            <h1>{t('identity.doneTitle')}</h1>
            <p>{t('identity.doneNote')}</p>
            {(state.result.preregister_bonus_credits ?? 0) > 0 && (
              <p className="identity-page__bonus" role="status">
                <Icon name="bolt" size={18} filled bold color="#ff9f43" />
                {t('identity.preregisterBonus', { n: (state.result.preregister_bonus_credits ?? 0).toLocaleString(locale) })}
              </p>
            )}
            <button type="button" className="payment-primary" onClick={finish}>{t('identity.continue')}</button>
          </div>
        ) : (
          <>
            <section className="identity-page__hero">
              <span><Icon name="verified_user" size={28} filled /></span>
              <h1>{t('identity.introEyebrow')}<br />{t('identity.introTitle')}</h1>
              <p>{t('identity.introBody')}</p>
            </section>

            <section className="identity-page__card">
              <h2>{t('identity.infoTitle')}</h2>
              <ul>
                <li><Icon name="check" size={14} bold /> {t('identity.infoBasic')}</li>
                <li><Icon name="check" size={14} bold /> {t('identity.infoPhone')}</li>
                <li><Icon name="check" size={14} bold /> {t('identity.infoCi')}</li>
              </ul>
              <p>{t('identity.methodHint')}</p>
            </section>

            <label className="identity-page__consent" id="identity-consent-hint">
              <input type="checkbox" checked={agreed} onChange={(event) => setAgreed(event.target.checked)} />
              <span><b>{t('terms.requiredParen')}</b> {t('identity.consent')}</span>
            </label>
            <button type="button" className="identity-page__privacy" onClick={() => setShowsPrivacy(true)}>
              {t('identity.viewConsent')}
            </button>

            {state.kind === 'error' && <p className="payment-inline-error" role="alert">{state.message}</p>}

            <button
              type="button"
              className="payment-primary"
              disabled={!agreed || state.kind === 'working'}
              // 동의 전에는 눌러도 아무 일이 없는데 그 이유가 어디에도 안 보였다.
              aria-describedby={agreed ? undefined : 'identity-consent-hint'}
              onClick={() => void start()}
            >
              {t(state.kind === 'working' ? 'identity.verifying' : 'identity.start')}
            </button>
            <p className="identity-page__footnote">{t('identity.secureNote')}</p>
          </>
        )}
      </main>
      <TermsDocumentSheet
        document={showsPrivacy ? 'identityPrivacyConsent' : null}
        onClose={() => setShowsPrivacy(false)}
      />
    </div>
  )
}

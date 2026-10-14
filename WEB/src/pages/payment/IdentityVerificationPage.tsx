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
      return { kind: 'error', message: params.get('message') ?? t('본인인증이 완료되지 않았습니다.') }
    }
    if (!redirectIdentityVerificationId) {
      return { kind: 'error', message: t('인증 번호가 없어 결과를 확인할 수 없습니다.') }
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
        setState({ kind: 'error', message: t('서비스 이용 연령 기준을 충족하지 않습니다.') })
        return
      }
      setState({ kind: 'success', result })
    } catch (error) {
      setState({
        kind: 'error',
        message: error instanceof Error ? error.message : t('본인인증 결과를 확인하지 못했습니다.'),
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
          setState({ kind: 'error', message: t('서비스 이용 연령 기준을 충족하지 않습니다.') })
          return
        }
        setState({ kind: 'success', result })
      })
      .catch((error) => {
        if (!controller.signal.aborted) {
          setState({
            kind: 'error',
            message: error instanceof Error ? error.message : t('본인인증 결과를 확인하지 못했습니다.'),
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
        message: error instanceof Error ? error.message : t('본인인증창을 열지 못했습니다.'),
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
        <ScreenHeader title={t('본인인증')} />
        <main className="payment-result">
          <span className="payment-result__icon"><Icon name="person" size={30} /></span>
          <h1>{t('로그인 후 인증해 주세요')}</h1>
          <p>{t('본인인증 결과는 회원 계정에 안전하게 연결됩니다.')}</p>
          <button type="button" className="payment-primary" onClick={() => navigate('/login')}>{t('로그인하기')}</button>
        </main>
      </div>
    )
  }

  return (
    <div className="payment-page">
      <ScreenHeader title={t('본인인증')} />
      <main className="identity-page">
        {checkingExisting ? (
          <div className="identity-page__result" role="status">{t('인증 결과 확인 중…')}</div>
        ) : existingVerification?.verified && state.kind === 'idle' ? (
          <div className="identity-page__result">
            <span className="payment-result__icon is-success"><Icon name="check" size={30} bold /></span>
            <h1>{t('본인인증을 완료했어요')}</h1>
            <p>{t('확인된 생년월일과 인증 정보는 계정 보호와 연령 확인에만 사용됩니다.')}</p>
            <button type="button" className="payment-primary" onClick={finish}>{t('계속하기')}</button>
          </div>
        ) : state.kind === 'success' ? (
          <div className="identity-page__result">
            <span className="payment-result__icon is-success"><Icon name="check" size={30} bold /></span>
            <h1>{t('본인인증을 완료했어요')}</h1>
            <p>{t('확인된 생년월일과 인증 정보는 계정 보호와 연령 확인에만 사용됩니다.')}</p>
            {(state.result.preregister_bonus_credits ?? 0) > 0 && (
              <p className="identity-page__bonus" role="status">
                <Icon name="bolt" size={18} filled bold color="#ff9f43" />
                {locale === 'ko-KR'
                  ? `사전신청 보너스 ${(state.result.preregister_bonus_credits ?? 0).toLocaleString(locale)} 크레딧이 지급됐어요`
                  : locale === 'ja-JP'
                    ? `事前登録ボーナス ${(state.result.preregister_bonus_credits ?? 0).toLocaleString(locale)} クレジットを付与しました`
                    : locale === 'hi-IN' ? `पहले पंजीकरण का बोनस: ${(state.result.preregister_bonus_credits ?? 0).toLocaleString(locale)} क्रेडिट जोड़े गए` : locale === 'es-ES' ? `Se añadieron ${(state.result.preregister_bonus_credits ?? 0).toLocaleString(locale)} créditos de bono por prerregistro` : `${(state.result.preregister_bonus_credits ?? 0).toLocaleString(locale)} pre-registration bonus credits added`}
              </p>
            )}
            <button type="button" className="payment-primary" onClick={finish}>{t('계속하기')}</button>
          </div>
        ) : (
          <>
            <section className="identity-page__hero">
              <span><Icon name="verified_user" size={28} filled /></span>
              <h1>{t('안전한 이용을 위해')}<br />{t('한 번만 확인할게요')}</h1>
              <p>{t('휴대폰 명의 정보를 통해 본인 여부와 서비스 이용 연령을 확인합니다.')}</p>
            </section>

            <section className="identity-page__card">
              <h2>{t('확인하는 정보')}</h2>
              <ul>
                <li><Icon name="check" size={14} bold /> {t('이름, 생년월일, 성별')}</li>
                <li><Icon name="check" size={14} bold /> {t('휴대전화번호와 내·외국인 여부')}</li>
                <li><Icon name="check" size={14} bold /> {t('중복 확인 정보(CI·DI, 제공되는 경우)')}</li>
              </ul>
              <p>{t('인증창에서 통신사와 PASS 또는 문자 인증을 선택할 수 있어요.')}</p>
            </section>

            <label className="identity-page__consent" id="identity-consent-hint">
              <input type="checkbox" checked={agreed} onChange={(event) => setAgreed(event.target.checked)} />
              <span><b>{t('(필수)')}</b> {t('본인확인을 위한 개인정보 수집·이용에 동의합니다.')}</span>
            </label>
            <button type="button" className="identity-page__privacy" onClick={() => setShowsPrivacy(true)}>
              {t('본인확인 개인정보 수집·이용 동의 보기')}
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
              {t(state.kind === 'working' ? '인증 결과 확인 중…' : '휴대폰 본인인증')}
            </button>
            <p className="identity-page__footnote">{t('인증 과정은 포트원과 본인확인기관의 보안창에서 진행됩니다.')}</p>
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

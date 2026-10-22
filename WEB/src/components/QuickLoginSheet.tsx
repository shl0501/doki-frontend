import { useCallback, useEffect, useRef, useState } from 'react'
import { createPortal } from 'react-dom'
import { googleButtonLocale, googleProvider, kakaoProvider } from '../api/socialLogin'
import { useLocale } from '../i18n/LocaleProvider'
import { displayText } from '../i18n/locale'
import { useAuthStore } from '../stores/authStore'
import { Icon } from './Icon'
import './QuickLoginSheet.css'

interface QuickLoginSheetProps {
  open: boolean
  onClose: () => void
  /** 로그인(가입 포함)이 끝났다. 부른 쪽이 하던 일을 이어서 한다. */
  onSignedIn: () => void
  /**
   * 카카오는 카카오 페이지를 다녀와야 해서 이 화면을 떠난다. 돌아온 뒤 이어서 갈 주소.
   * 로그인 화면이 이 주소로 보내 준다.
   */
  returnTo: string
  title?: string
  description?: string
}

/**
 * 화면을 옮기지 않고 띄우는 간이 로그인. 결제 직전처럼 하던 일을 끊으면 안 되는 자리에 쓴다.
 *
 * 처음 오는 사람은 여기서 가입까지 끝난다(소셜 로그인이 곧 가입이다). 약관 동의와 프로필 입력은
 * 로그인 뒤 앱이 원래 하던 대로 한 번 묻는다.
 */
export function QuickLoginSheet(props: QuickLoginSheetProps) {
  if (!props.open) return null
  return <QuickLoginBody {...props} />
}

function QuickLoginBody({ onClose, onSignedIn, returnTo, title, description }: QuickLoginSheetProps) {
  const { locale, t } = useLocale()
  const status = useAuthStore((state) => state.status)
  const isLoading = useAuthStore((state) => state.isLoading)
  const errorMessage = useAuthStore((state) => state.errorMessage)
  const loginWithGoogle = useAuthStore((state) => state.loginWithGoogle)
  const clearError = useAuthStore((state) => state.clearError)
  const signOut = useAuthStore((state) => state.signOut)
  const googleSlot = useRef<HTMLDivElement | null>(null)
  const [googleState, setGoogleState] = useState<'loading' | 'ready' | 'error'>(
    googleProvider.isConfigured() ? 'loading' : 'error',
  )
  const [googleAttempt, setGoogleAttempt] = useState(0)
  const [kakaoBusy, setKakaoBusy] = useState(false)
  const [providerError, setProviderError] = useState<string | null>(null)
  const startedAsMember = useRef(status === 'member')

  // 회원이 되는 순간 이어서 간다. 게스트 세션은 회원이 아니다.
  useEffect(() => {
    if (status === 'member' && !startedAsMember.current) onSignedIn()
  }, [onSignedIn, status])

  useEffect(() => {
    const onKey = (event: KeyboardEvent) => {
      if (event.key === 'Escape') onClose()
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [onClose])

  useEffect(() => {
    const slot = googleSlot.current
    if (!slot || !googleProvider.isConfigured()) return undefined
    let dispose: (() => void) | null = null
    let cancelled = false
    void googleProvider
      .renderButton(
        slot,
        (idToken) => {
          void loginWithGoogle(idToken)
        },
        googleButtonLocale(locale),
      )
      .then((cleanup) => {
        if (cancelled) {
          cleanup()
          return
        }
        dispose = cleanup
        window.requestAnimationFrame(() => {
          if (!cancelled) setGoogleState(slot.childElementCount > 0 ? 'ready' : 'error')
        })
      })
      .catch(() => {
        if (!cancelled) setGoogleState('error')
      })
    return () => {
      cancelled = true
      dispose?.()
    }
  }, [googleAttempt, locale, loginWithGoogle])

  const onKakao = useCallback(() => {
    clearError()
    setProviderError(null)
    try {
      window.sessionStorage.setItem('dokilabs.loginReturnTo', returnTo)
    } catch {
      /* 저장소를 막은 브라우저 — 돌아온 뒤 기본 화면으로 간다 */
    }
    // 게스트 세션을 쥔 채로 돌아오면 로그인 화면이 카카오 코드를 쓰기 전에 앞으로 보내 버린다.
    if (status === 'guest') signOut()
    setKakaoBusy(true)
    void kakaoProvider
      .authorize()
      .catch(() => setProviderError(t('login.kakaoLoadFailed')))
      .finally(() => setKakaoBusy(false))
  }, [clearError, returnTo, signOut, status, t])

  const busy = isLoading || kakaoBusy
  // 스토어 오류는 키(모듈 문구) 또는 서버 문장, providerError 는 이미 번역한 글이다.
  const failure = errorMessage ? displayText(t, errorMessage) : providerError

  return createPortal(
    <div className="quick-login-root">
      <button type="button" className="quick-login__scrim" aria-label={t('common.close')} onClick={onClose} />
      <div className="quick-login" role="dialog" aria-modal="true" aria-labelledby="quick-login-title">
        <button type="button" className="quick-login__close" aria-label={t('common.close')} onClick={onClose}>
          <Icon name="close" size={20} bold />
        </button>
        <img className="quick-login__icon" src="/images/promo/app-icon.webp" alt="" width={52} height={52} />
        <h2 id="quick-login-title">{title ?? t('login.quickTitle')}</h2>
        <p className="quick-login__lead">
          {description ?? t('login.quickDescription')}
        </p>

        <div className="quick-login__buttons" aria-busy={busy}>
          {kakaoProvider.isConfigured() && (
            <button type="button" className="quick-login__social is-kakao" onClick={onKakao} disabled={busy}>
              <img src="/images/auth/kakao.svg" alt="" aria-hidden="true" />
              <span>{t('login.continueKakao')}</span>
            </button>
          )}
          {googleProvider.isConfigured() && (
            <div className={`quick-login__google is-${googleState}`}>
              <button
                type="button"
                className="quick-login__social is-google"
                disabled={googleState !== 'error' || busy}
                onClick={() => {
                  setGoogleState('loading')
                  setGoogleAttempt((attempt) => attempt + 1)
                }}
                aria-hidden={googleState === 'ready'}
                tabIndex={googleState === 'ready' ? -1 : 0}
              >
                {googleState === 'loading' ? (
                  <span className="quick-login__spinner" aria-hidden="true" />
                ) : (
                  <img src="/images/auth/google.png" alt="" aria-hidden="true" />
                )}
                <span>{googleState === 'error' ? t('login.reloadGoogle') : t('login.continueGoogle')}</span>
              </button>
              {/* 실제 클릭은 투명하게 얹힌 GIS 공식 버튼이 받는다(로그인 화면과 같은 방식). */}
              <div className="quick-login__google-slot" ref={googleSlot} />
            </div>
          )}
          {!kakaoProvider.isConfigured() && !googleProvider.isConfigured() && (
            <p className="quick-login__notice">{t('login.socialUnavailable')}</p>
          )}
        </div>

        {failure && (
          <p className="quick-login__error" role="alert">
            {failure}
          </p>
        )}
        {busy && (
          <p className="quick-login__busy" role="status">
            <span className="quick-login__spinner" aria-hidden="true" />
            {t('login.processing')}
          </p>
        )}
        <p className="quick-login__terms">{t('login.termsNotice')}</p>
      </div>
    </div>,
    document.body,
  )
}

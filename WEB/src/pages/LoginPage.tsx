import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { useLocation, useNavigate, useSearchParams } from 'react-router-dom'
import { Icon } from '../components/Icon'
import { TermsDocumentSheet } from '../components/TermsDocumentSheet'
import { googleProvider, kakaoProvider } from '../api/socialLogin'
import { loginReturnPath } from '../domain/navigation'
import type { TermsDocumentId } from '../domain/termsDocuments'
import { useAuthStore } from '../stores/authStore'
import { useRemoteString } from '../stores/remoteConfigStore'
import './LoginPage.css'
import { useLocale } from '../i18n/LocaleProvider'

/**
 * iOS `LoginView.swift` 대응.
 *
 * 풀블리드 영상 배경 + 하단 그라데이션, 브랜드(40 bold) + 태그라인,
 * 소셜 버튼 + 게스트 + 약관 한 줄. 애플은 웹에서 Service ID 가 필요해 빼 뒀다.
 *
 * 배경 영상은 iOS 번들의 `login_bg.mp4` 를 그대로 옮겨 왔다(`public/media/login-bg.mp4`).
 * 못 받으면 그라데이션만 남는다 — `<video>` 가 실패해도 아래 스크림이 화면을 채운다.
 */
export default function LoginPage() {
  const navigate = useNavigate()
  const location = useLocation()
  const [searchParams, setSearchParams] = useSearchParams()

  const status = useAuthStore((state) => state.status)
  const isLoading = useAuthStore((state) => state.isLoading)
  const errorMessage = useAuthStore((state) => state.errorMessage)
  const continueAsGuest = useAuthStore((state) => state.continueAsGuest)
  const loginWithGoogle = useAuthStore((state) => state.loginWithGoogle)
  const loginWithKakaoCode = useAuthStore((state) => state.loginWithKakaoCode)
  const clearError = useAuthStore((state) => state.clearError)
  const { locale, t } = useLocale()

  const googleSlot = useRef<HTMLDivElement | null>(null)
  const [googleAttempt, setGoogleAttempt] = useState(0)
  const [googleState, setGoogleState] = useState<'loading' | 'ready' | 'error'>(
    googleProvider.isConfigured() ? 'loading' : 'error',
  )
  const [kakaoBusy, setKakaoBusy] = useState(false)
  const [providerError, setProviderError] = useState<string | null>(null)
  /** 약관 링크가 여는 문서 — iOS `doc://` OpenURLAction 대응. */
  const [presentedDocument, setPresentedDocument] = useState<TermsDocumentId | null>(null)

  const stateReturnPath = loginReturnPath((location.state as { from?: unknown } | null)?.from)
  const returnTo = useMemo(() => {
    if (stateReturnPath) return stateReturnPath
    try {
      return loginReturnPath(window.sessionStorage.getItem('dokilabs.loginReturnTo')) ?? '/explore'
    } catch {
      return '/explore'
    }
  }, [stateReturnPath])

  const finishLogin = useCallback(() => {
    try {
      window.sessionStorage.removeItem('dokilabs.loginReturnTo')
    } catch {
      /* 저장소를 막은 브라우저에서도 로그인 자체는 계속한다. */
    }
    navigate(returnTo, { replace: true })
  }, [navigate, returnTo])

  // 로그인 성공과 이미 로그인된 상태의 직접 진입을 한 경로로 처리한다.
  useEffect(() => {
    if (status === 'guest' || status === 'member') finishLogin()
  }, [finishLogin, status])

  /* -------- 구글: GIS 공식 버튼을 슬롯에 그린다 -------- */
  useEffect(() => {
    const slot = googleSlot.current
    if (!slot || !googleProvider.isConfigured()) return

    let dispose: (() => void) | null = null
    let cancelled = false
    setGoogleState('loading')

    void googleProvider
      .renderButton(
        slot,
        (idToken) => {
          void loginWithGoogle(idToken)
        },
        locale === 'ko-KR' ? 'ko' : locale === 'ja-JP' ? 'ja' : 'en',
      )
      .then((cleanup) => {
        if (cancelled) cleanup()
        else {
          dispose = cleanup
          // GIS 는 잘못된 허용 도메인 같은 설정 오류에서 reject 없이 버튼을 안 그릴 수 있다.
          // 다음 프레임에 실제 렌더 결과를 확인해 빈 공간 대신 복구 동작을 보여 준다.
          window.requestAnimationFrame(() => {
            if (!cancelled) setGoogleState(slot.childElementCount > 0 ? 'ready' : 'error')
          })
        }
      })
      .catch(() => {
        if (!cancelled) setGoogleState('error')
      })

    return () => {
      cancelled = true
      dispose?.()
    }
  }, [googleAttempt, locale, loginWithGoogle])

  /* -------- 카카오: 돌아온 ?code= 를 검증한 뒤 서버 교환 엔드포인트로 보낸다 -------- */
  useEffect(() => {
    const code = searchParams.get('code')
    if (!code || !kakaoProvider.isConfigured()) return

    const verifiedCode = kakaoProvider.consumeCallback(code, searchParams.get('state'))
    // 새로고침으로 같은 code 를 두 번 쓰지 않게 주소부터 지운다.
    setSearchParams({}, { replace: true })
    if (!verifiedCode) return
    setKakaoBusy(true)

    void loginWithKakaoCode(verifiedCode, kakaoProvider.redirectUri())
      .finally(() => setKakaoBusy(false))
  }, [searchParams, setSearchParams, loginWithKakaoCode])

  const onGuest = useCallback(() => {
    clearError()
    setProviderError(null)
    void continueAsGuest()
  }, [clearError, continueAsGuest])

  const onKakao = useCallback(() => {
    clearError()
    setProviderError(null)
    try {
      // 카카오 페이지를 다녀오면 React location.state가 사라질 수 있어 탭 저장소에도 남긴다.
      window.sessionStorage.setItem('dokilabs.loginReturnTo', returnTo)
    } catch {
      /* 저장 불가 환경에서는 기본 탐색 화면으로 복귀한다. */
    }
    setKakaoBusy(true)
    void kakaoProvider
      .authorize()
      .catch(() => setProviderError(t('카카오 로그인을 불러오지 못했습니다. 잠시 후 다시 시도해 주세요.')))
      .finally(() => setKakaoBusy(false))
  }, [clearError, returnTo, t])

  const busy = isLoading || kakaoBusy
  // 태그라인은 서버 설정(copy.login_tagline)이 원본이다.
  const remoteTagline = useRemoteString('copy.login_tagline', 'AI 캐릭터와 나누는\n오늘의 특별한 순간')
  const tagline = t(remoteTagline)

  return (
    <div className="app-canvas login" data-theme="dark">
      <div className="login__bg">
        <video
          src="/media/login-bg.mp4"
          autoPlay
          muted
          loop
          playsInline
          preload="auto"
          aria-hidden="true"
        />
        <div className="login__scrim" />
        <div className="login__visual-copy">
          <span>AI CHARACTER EXPERIENCE</span>
          <h2>{t('화면 너머의 캐릭터와\n진짜 대화를 시작하세요.').split('\n').map((line, index) => <span key={line}>{index > 0 && <br />}{line}</span>)}</h2>
          <p>{t('기억이 이어지는 대화부터 몰입감 있는 영상통화까지.')}</p>
        </div>
      </div>

      <div className="login__content">
        <button type="button" className="login__home" onClick={() => navigate('/home')}>
          <Icon name="arrow_back" size={17} />
          {t('홈으로')}
        </button>
        <div className="spacer" />

        <div className="login__brand">
          <h1>PING</h1>
          <p>{tagline}</p>
        </div>

        <div className="login__buttons" aria-busy={busy}>
          {kakaoProvider.isConfigured() && (
            <button type="button" className="login__social login__social--kakao" onClick={onKakao} disabled={busy}>
              <KakaoMark />
              <span>{t('카카오로 계속하기')}</span>
            </button>
          )}

          {googleProvider.isConfigured() ? (
            <div className={`login__google-provider is-${googleState}`}>
              <div className="login__google-slot" ref={googleSlot} />
              {googleState !== 'ready' && (
                <button
                  type="button"
                  className="login__google-fallback"
                  disabled={googleState === 'loading' || busy}
                  onClick={() => setGoogleAttempt((attempt) => attempt + 1)}
                >
                  {googleState === 'loading' ? (
                    <span className="login__provider-spinner" aria-hidden="true" />
                  ) : (
                    <GoogleMark />
                  )}
                  <span>
                    {googleState === 'loading'
                      ? t('Google 로그인 불러오는 중...')
                      : t('Google 로그인 다시 불러오기')}
                  </span>
                </button>
              )}
            </div>
          ) : null}

          {!kakaoProvider.isConfigured() && !googleProvider.isConfigured() && (
            <p className="login__notice">
              {t('소셜 로그인은 현재 이용할 수 없어요')}
              <br />
              {t('로그인 없이 둘러볼 수 있어요')}
            </p>
          )}
        </div>

        <button type="button" className="login__guest" onClick={onGuest} disabled={busy}>
          {t('로그인 없이 둘러보기')}
        </button>

        {/* 예전에는 문장 속 링크였는데, 링크 히트 영역이 글자 크기뿐이라 HIG 최소 터치 크기(44pt)에
            못 미쳤다. 문장과 링크 버튼을 분리한다(iOS termsNotice). */}
        <div className="login__terms">
          <p>{t('계속 진행하면 아래 약관에 동의하게 됩니다')}</p>
          <div className="login__terms-links">
            <button type="button" onClick={() => setPresentedDocument('termsOfService')}>
              {t('이용약관')}
            </button>
            <span>·</span>
            <button type="button" onClick={() => setPresentedDocument('privacyPolicy')}>
              {t('개인정보처리방침')}
            </button>
          </div>
        </div>

        <div style={{ height: 20 }} />
      </div>

      {/* iOS 는 .alert("로그인 실패") — 인라인 카드가 아니라 모달로 띄운다. */}
      {(errorMessage || providerError) && (
        <div className="login__alert-root" role="alertdialog" aria-modal="true">
          <div className="login__alert">
            <strong>{t('로그인 실패')}</strong>
            <span>{errorMessage || providerError}</span>
            <button
              type="button"
              onClick={() => {
                clearError()
                setProviderError(null)
              }}
            >
              {t('확인')}
            </button>
          </div>
        </div>
      )}

      {/* iOS loadingOverlay — 0.35 스크림 + ultraThinMaterial 카드 + 대형 스피너 */}
      {busy && (
        <div className="login__loading">
          <div className="login__loading-card">
            <div className="spinner spinner--large" />
            <span>{t('로그인 처리 중...')}</span>
          </div>
        </div>
      )}

      <TermsDocumentSheet document={presentedDocument} onClose={() => setPresentedDocument(null)} />
    </div>
  )
}

function KakaoMark() {
  return (
    <svg className="login__provider-mark" viewBox="0 0 24 24" aria-hidden="true">
      <path d="M12 3C6.48 3 2 6.5 2 10.82c0 2.76 1.83 5.18 4.59 6.57l-.93 3.42a.48.48 0 0 0 .73.52l4.07-2.69c.5.06 1.01.1 1.54.1 5.52 0 10-3.5 10-7.92S17.52 3 12 3Z" />
    </svg>
  )
}

function GoogleMark() {
  return (
    <svg className="login__provider-mark" viewBox="0 0 24 24" aria-hidden="true">
      <path fill="#4285F4" d="M21.6 12.23c0-.71-.06-1.4-.18-2.06H12v3.9h5.38a4.6 4.6 0 0 1-2 3.02v2.53h3.24c1.9-1.75 2.98-4.33 2.98-7.39Z" />
      <path fill="#34A853" d="M12 22c2.7 0 4.97-.9 6.62-2.38l-3.24-2.53c-.9.6-2.05.96-3.38.96-2.61 0-4.82-1.76-5.61-4.13H3.04v2.61A10 10 0 0 0 12 22Z" />
      <path fill="#FBBC05" d="M6.39 13.92A6.02 6.02 0 0 1 6.07 12c0-.67.12-1.32.32-1.92V7.47H3.04A10 10 0 0 0 2 12c0 1.61.39 3.14 1.04 4.53l3.35-2.61Z" />
      <path fill="#EA4335" d="M12 5.95c1.47 0 2.79.51 3.83 1.5l2.87-2.88A9.63 9.63 0 0 0 12 2a10 10 0 0 0-8.96 5.47l3.35 2.61C7.18 7.71 9.39 5.95 12 5.95Z" />
    </svg>
  )
}

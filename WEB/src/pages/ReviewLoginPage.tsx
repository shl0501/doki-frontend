import { useEffect, useState, type FormEvent } from 'react'
import { useNavigate } from 'react-router-dom'
import { useAuthStore } from '../stores/authStore'
import './LoginPage.css'
import './ReviewLoginPage.css'

/**
 * 결제대행사·스토어 심사 담당자 전용 로그인. 일반 로그인 화면 어디에서도 링크하지 않는다.
 *
 * 심사 담당자는 카카오·구글 계정으로 가입할 수 없고 휴대폰 본인인증도 할 수 없다. 서버
 * (`POST /api/v1/auth/review`)가 이 계정을 본인인증을 마친 성인으로 기록해 결제 전 인증
 * 화면이 뜨지 않는다. 서버에 아이디·비밀번호가 설정돼 있지 않으면 404 로 닫혀 있다.
 */
export default function ReviewLoginPage() {
  const navigate = useNavigate()
  const status = useAuthStore((state) => state.status)
  const isLoading = useAuthStore((state) => state.isLoading)
  const errorMessage = useAuthStore((state) => state.errorMessage)
  const loginForReview = useAuthStore((state) => state.loginForReview)
  const clearError = useAuthStore((state) => state.clearError)

  const [loginId, setLoginId] = useState('')
  const [password, setPassword] = useState('')
  const [submitted, setSubmitted] = useState(false)

  // 이 화면에서 로그인에 성공했을 때만 넘어간다. 게스트로 들어와 있던 브라우저도 여기서 로그인할 수 있어야 한다.
  useEffect(() => {
    if (submitted && status === 'member') navigate('/explore', { replace: true })
  }, [navigate, status, submitted])

  useEffect(() => () => clearError(), [clearError])

  const onSubmit = async (event: FormEvent) => {
    event.preventDefault()
    if (!loginId.trim() || !password || isLoading) return
    setSubmitted(true)
    const ok = await loginForReview(loginId.trim(), password)
    if (!ok) setSubmitted(false)
  }

  return (
    <div className="app-canvas login" data-theme="dark">
      <div className="login__content">
        <div className="spacer" />

        <div className="login__brand">
          <h1>PING</h1>
          <p>심사 계정 로그인</p>
        </div>

        <form className="login__buttons review-login__form" onSubmit={onSubmit} aria-busy={isLoading}>
          <label className="review-login__field">
            <span>아이디</span>
            <input
              type="text"
              autoComplete="username"
              autoCapitalize="none"
              spellCheck={false}
              value={loginId}
              onChange={(event) => setLoginId(event.target.value)}
              disabled={isLoading}
            />
          </label>
          <label className="review-login__field">
            <span>비밀번호</span>
            <input
              type="password"
              autoComplete="current-password"
              value={password}
              onChange={(event) => setPassword(event.target.value)}
              disabled={isLoading}
            />
          </label>

          {errorMessage && (
            <p className="review-login__error" role="alert">
              {errorMessage}
            </p>
          )}

          <button
            type="submit"
            className="login__social review-login__submit"
            disabled={isLoading || !loginId.trim() || !password}
          >
            {isLoading ? '확인 중…' : '로그인'}
          </button>
        </form>

        <div className="spacer" />
      </div>
    </div>
  )
}

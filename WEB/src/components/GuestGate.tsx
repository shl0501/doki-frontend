import { useLocation, useNavigate } from 'react-router-dom'
import { Icon } from './Icon'
import { locationPath } from '../domain/navigation'
import { useAuthStore } from '../stores/authStore'
import { useLocale } from '../i18n/LocaleProvider'
import './GuestGate.css'

/**
 * 게스트에게 "왜 비어 있는지와 무엇을 하면 되는지"만 한가운데에 두는 화면.
 *
 * iOS 의 세 자리 — `SettingsView.guestGate`(MY 탭 배경), `ShortsView.guestShortsWall`,
 * `VideoCallView.guestWallBody`(검정 0.94 전면) — 가 같은 몸통이라 하나로 합쳤다.
 * 재시도 버튼을 주지 않는다. 눌러도 같은 벽이라 "고장났다"로 읽힌다.
 */
interface GuestGateProps {
  /** panel = 라이트 배경(MY 탭) / wall = 검정 0.94 전면 덮개(숏츠·통화) */
  variant: 'panel' | 'wall'
  title: string
  /** `\n` 으로 줄을 나눈다(iOS Text 와 같은 문구를 그대로 넣는다). */
  body: string
  /** 안 넘기면 게스트 세션을 접고 로그인 화면으로 간다(iOS authManager.signOut()). */
  onLogin?: () => void
  /** "목록으로"/"돌아가기" 같은 보조 동작. */
  secondary?: { label: string; onClick: () => void }
}

export function GuestGate({ variant, title, body, onLogin, secondary }: GuestGateProps) {
  const { t } = useLocale()
  const navigate = useNavigate()
  const location = useLocation()
  const signOut = useAuthStore((state) => state.signOut)

  const login = () => {
    if (onLogin) {
      onLogin()
      return
    }
    // 게스트 세션을 접으면 앱이 로그인 화면으로 돌아간다.
    signOut()
    navigate('/login', {
      replace: true,
      state: { from: locationPath(location) },
    })
  }

  return (
    <div className={`guest-gate guest-gate--${variant}`} data-theme={variant === 'wall' ? 'dark' : undefined}>
      <div className="guest-gate__body">
        <Icon name="person_add" size={44} className="guest-gate__icon" />
        <strong className="guest-gate__title">{title}</strong>
        <p className="guest-gate__text">{body}</p>
        <button type="button" className="guest-gate__login" onClick={login}>
          {t('common.login')}
        </button>
        {secondary && (
          <button type="button" className="guest-gate__secondary" onClick={secondary.onClick}>
            {secondary.label}
          </button>
        )}
      </div>
    </div>
  )
}

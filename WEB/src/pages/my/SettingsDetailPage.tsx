import { useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { Icon } from '../../components/Icon'
import { ScreenHeader } from '../../components/ScreenHeader'
import { AccountSettingsSheet } from './AccountSettingsSheet'
import { NotificationSettingsSheet } from './NotificationSettingsSheet'
import { TermsPolicyListSheet } from './TermsPolicyListSheet'
import { settingsDetailSections } from '../../config/sampleData'
import { useAuthStore } from '../../stores/authStore'
import './SettingsDetailPage.css'

/**
 * 설정 상세. iOS `SettingsDetailView` 대응.
 *
 * 아직 항목별 화면이 다 없어서 되는 것부터 잇는다(iOS 와 같은 제목 매칭):
 * 약관 및 정책 / 계정 설정 / 알림 설정 → 시트, 나머지는 no-op.
 */
export default function SettingsDetailPage() {
  const navigate = useNavigate()
  const signOut = useAuthStore((state) => state.signOut)

  const [showsTermsPolicies, setShowsTermsPolicies] = useState(false)
  const [showsAccountSettings, setShowsAccountSettings] = useState(false)
  const [showsNotificationSettings, setShowsNotificationSettings] = useState(false)

  const openByTitle = (title: string) => {
    switch (title) {
      case '약관 및 정책':
        setShowsTermsPolicies(true)
        break
      case '계정 설정':
        setShowsAccountSettings(true)
        break
      case '알림 설정':
        setShowsNotificationSettings(true)
        break
      default:
        break
    }
  }

  return (
    <div className="settings-detail">
      <ScreenHeader
        title="설정"
        right={
          <button
            type="button"
            className="settings-detail__signout"
            onClick={() => {
              signOut()
              navigate('/login', { replace: true })
            }}
          >
            로그아웃
          </button>
        }
      />

      <div className="settings-detail__body">
        {settingsDetailSections.map((section) => (
          <section key={section.id} className="settings-detail__section">
            <h2>{section.title}</h2>
            <div className="settings-detail__rows">
              {section.items.map((item) => (
                <button
                  key={item.id}
                  type="button"
                  className="settings-detail__row"
                  onClick={() => openByTitle(item.title)}
                >
                  {item.icon && (
                    <span className="settings-detail__icon">
                      <Icon name={item.icon} size={16} filled bold />
                    </span>
                  )}
                  <span className="settings-detail__text">
                    <strong>{item.title}</strong>
                    {item.subtitle && <span>{item.subtitle}</span>}
                  </span>
                  <Icon name="chevron_right" size={12} bold color="var(--secondary-text)" />
                </button>
              ))}
            </div>
          </section>
        ))}
      </div>

      <TermsPolicyListSheet open={showsTermsPolicies} onClose={() => setShowsTermsPolicies(false)} />
      <AccountSettingsSheet
        open={showsAccountSettings}
        onClose={() => setShowsAccountSettings(false)}
      />
      <NotificationSettingsSheet
        open={showsNotificationSettings}
        onClose={() => setShowsNotificationSettings(false)}
      />
    </div>
  )
}

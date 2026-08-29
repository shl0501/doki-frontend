import { useNavigate } from 'react-router-dom'
import { Icon } from '../../components/Icon'
import { ScreenHeader } from '../../components/ScreenHeader'
import { settingsDetailSections } from '../../config/sampleData'
import { useAuthStore } from '../../stores/authStore'
import './SettingsDetailPage.css'

/**
 * 설정 상세. iOS `SettingsDetailView` 대응.
 *
 * 각 행은 아직 동작이 없다(iOS 도 `Button {}` 빈 액션이다). 화면 구조와 문구만
 * 그대로 옮겨 두고, 기능이 붙을 때 이 파일만 고치면 되게 한다.
 */
export default function SettingsDetailPage() {
  const navigate = useNavigate()
  const signOut = useAuthStore((state) => state.signOut)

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
                <button key={item.id} type="button" className="settings-detail__row">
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
    </div>
  )
}

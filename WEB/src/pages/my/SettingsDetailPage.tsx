import { useState } from 'react'
import { useLocation, useNavigate } from 'react-router-dom'
import { ConfirmDialog } from '../../components/ConfirmDialog'
import { Icon } from '../../components/Icon'
import { ScreenHeader } from '../../components/ScreenHeader'
import { ThemeToggle } from '../../components/ThemeToggle'
import { TermsDocumentSheet } from '../../components/TermsDocumentSheet'
import { AccountSettingsSheet } from './AccountSettingsSheet'
import { AppInfoSheet } from './AppInfoSheet'
import { BlockedListSheet } from './BlockedListSheet'
import { NoticeListSheet } from './NoticeListSheet'
import { NotificationSettingsSheet } from './NotificationSettingsSheet'
import { SupportSheet } from './SupportSheet'
import { TermsPolicyListSheet } from './TermsPolicyListSheet'
import { settingsDetailSections } from '../../config/sampleData'
import { useAuthStore } from '../../stores/authStore'
import { locationPath } from '../../domain/navigation'
import './SettingsDetailPage.css'
import { localeLabel, type AppLocale } from '../../i18n/locale'
import { useLocale } from '../../i18n/LocaleProvider'
import { memberApi } from '../../api/memberApi'
import { useAudienceStore } from '../../stores/audienceStore'
import { useRemoteString } from '../../stores/remoteConfigStore'

/**
 * 설정 상세. iOS `SettingsDetailView` 대응 — 행 8종이 전부 시트로 이어진다.
 *
 * 헤더 우측: 게스트에게 "로그아웃"은 어색하다 — 로그인 화면으로 보내는 버튼이다. 회원은 오터치
 * 한 번에 세션이 날아가지 않게 한 번 묻는다(iOS alert).
 */
export default function SettingsDetailPage() {
  const navigate = useNavigate()
  const location = useLocation()
  const status = useAuthStore((state) => state.status)
  const signOut = useAuthStore((state) => state.signOut)
  const isGuest = status === 'guest'
  const viewerCountry = useAudienceStore((state) => state.viewerCountry)
  const verificationRequired = useRemoteString('content.identity_verification_required', 'true') !== 'false'

  const [showsTermsPolicies, setShowsTermsPolicies] = useState(false)
  const [showsAccountSettings, setShowsAccountSettings] = useState(false)
  const [showsNotificationSettings, setShowsNotificationSettings] = useState(false)
  const [showsBlockedList, setShowsBlockedList] = useState(false)
  const [showsNotices, setShowsNotices] = useState(false)
  const [showsAppInfo, setShowsAppInfo] = useState(false)
  const [showsPrivacyDoc, setShowsPrivacyDoc] = useState(false)
  const [showsSupport, setShowsSupport] = useState(false)
  const [showsSignOutConfirm, setShowsSignOutConfirm] = useState(false)
  const { locale, setLocale, t } = useLocale()

  const changeLocale = (next: AppLocale) => {
    setLocale(next)
    if (status === 'member') {
      void memberApi.updatePreferences({ preferred_locale: next }).catch(() => undefined)
    } else if (status === 'guest') {
      void memberApi.syncGuestPreferences(next).catch(() => undefined)
    }
  }

  const leave = () => {
    signOut()
    navigate('/login', {
      replace: true,
      state: isGuest ? { from: locationPath(location) } : undefined,
    })
  }

  const openByTitle = (title: string) => {
    switch (title) {
      case 'settings.terms':
        setShowsTermsPolicies(true)
        break
      case 'settings.account':
        setShowsAccountSettings(true)
        break
      case 'identity.title':
        navigate('/identity-verification')
        break
      case 'settings.notifications':
        setShowsNotificationSettings(true)
        break
      case 'settings.blocked':
        setShowsBlockedList(true)
        break
      case 'settings.notices':
        setShowsNotices(true)
        break
      case 'settings.appInfo':
        setShowsAppInfo(true)
        break
      case 'settings.privacy':
        setShowsPrivacyDoc(true)
        break
      case 'settings.support':
        setShowsSupport(true)
        break
      default:
        break
    }
  }

  return (
    <div className="settings-detail">
      <ScreenHeader
        title={t('common.settings')}
        right={
          isGuest ? (
            <button type="button" className="settings-detail__login" onClick={leave}>
              {t('common.loginAction')}
            </button>
          ) : (
            <button
              type="button"
              className="settings-detail__signout"
              onClick={() => setShowsSignOutConfirm(true)}
            >
              {t('my.logout')}
            </button>
          )
        }
      />

      <div className="settings-detail__body">
        <section className="settings-detail__section">
          <h2>{t('settings.display')}</h2>
          <div className="settings-detail__rows">
            <ThemeToggle className="settings-detail__theme" />
            <label className="settings-detail__row" htmlFor="language-select">
              <span className="settings-detail__text"><strong>{t('settings.language')}</strong><span>{t('settings.languageSubtitle')}</span></span>
              <select id="language-select" value={locale} onChange={(event) => changeLocale(event.target.value as AppLocale)}>
                <option value="ko-KR">{localeLabel('ko-KR')}</option>
                <option value="en-US">{localeLabel('en-US')}</option>
                <option value="ja-JP">{localeLabel('ja-JP')}</option>
                <option value="hi-IN">{localeLabel('hi-IN')}</option>
                <option value="es-ES">{localeLabel('es-ES')}</option>
              </select>
            </label>
          </div>
        </section>

        {settingsDetailSections.map((section) => (
          <section key={section.id} className="settings-detail__section">
            <h2>{t(section.title)}</h2>
            <div className="settings-detail__rows">
              {section.items.filter((item) => item.title !== 'identity.title' || (verificationRequired && viewerCountry === 'KR')).map((item) => (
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
                    <strong>{t(item.title)}</strong>
                    {item.subtitle && <span>{t(item.subtitle)}</span>}
                  </span>
                  <Icon name="chevron_right" size={12} bold color="var(--secondary-text)" />
                </button>
              ))}
            </div>
          </section>
        ))}
      </div>

      <ConfirmDialog
        open={showsSignOutConfirm}
        title={t('settings.logoutConfirmTitle')}
        message={t('settings.logoutConfirmMessage')}
        actions={[
          { label: t('my.logout'), destructive: true, onClick: leave },
          { label: t('common.cancel'), cancel: true, onClick: () => setShowsSignOutConfirm(false) },
        ]}
      />

      <TermsPolicyListSheet open={showsTermsPolicies} onClose={() => setShowsTermsPolicies(false)} />
      <AccountSettingsSheet open={showsAccountSettings} onClose={() => setShowsAccountSettings(false)} />
      <NotificationSettingsSheet
        open={showsNotificationSettings}
        onClose={() => setShowsNotificationSettings(false)}
      />
      <BlockedListSheet open={showsBlockedList} onClose={() => setShowsBlockedList(false)} />
      <NoticeListSheet open={showsNotices} onClose={() => setShowsNotices(false)} />
      <AppInfoSheet open={showsAppInfo} onClose={() => setShowsAppInfo(false)} />
      <SupportSheet open={showsSupport} onClose={() => setShowsSupport(false)} />
      <TermsDocumentSheet
        document={showsPrivacyDoc ? 'privacyPolicy' : null}
        onClose={() => setShowsPrivacyDoc(false)}
      />
    </div>
  )
}

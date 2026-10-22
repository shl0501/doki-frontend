import { useEffect, useState } from 'react'
import { Sheet } from '../../components/Sheet'
import { ConfirmDialog } from '../../components/ConfirmDialog'
import { useAuthStore } from '../../stores/authStore'
import { useConsentStore } from '../../stores/consentStore'
import { useLocale } from '../../i18n/LocaleProvider'
import './SettingsSheets.css'

/**
 * 설정 > 알림 설정 — iOS `NotificationSettingsView` 대응.
 *
 * 마케팅 수신 토글은 동의 기록(consentStore)에 바로 쓴다. iOS의 OS 설정 딥링크와 달리
 * 웹 푸시는 아직 연결돼 있지 않으므로, 눌러도 할 일이 없는 시스템 알림 행은 보여주지 않는다.
 */
interface NotificationSettingsSheetProps {
  open: boolean
  onClose: () => void
}

export function NotificationSettingsSheet({ open, onClose }: NotificationSettingsSheetProps) {
  const { t } = useLocale()
  const member = useAuthStore((state) => state.member)
  const readOptIn = useConsentStore((state) => state.marketingOptIn)
  const setOptIn = useConsentStore((state) => state.setMarketingOptIn)
  const revision = useConsentStore((state) => state.revision)

  const [marketingOptIn, setMarketingOptIn] = useState(false)
  const [isSaving, setIsSaving] = useState(false)
  const [saveFailed, setSaveFailed] = useState(false)

  useEffect(() => {
    if (open && member) setMarketingOptIn(readOptIn(member.id))
  }, [open, member, readOptIn, revision])

  const toggle = async () => {
    if (!member || isSaving) return
    const previous = marketingOptIn
    const next = !marketingOptIn
    setMarketingOptIn(next)
    setIsSaving(true)
    const saved = await setOptIn(member.id, next)
    setIsSaving(false)
    if (!saved) {
      setMarketingOptIn(previous)
      setSaveFailed(true)
    }
  }

  return (
    <Sheet open={open} onClose={onClose} detent="large">
      <div className="settings-sheet">
        <div className="settings-sheet__bar">
          <h2>{t('settings.notifications')}</h2>
          <button type="button" className="settings-sheet__close" onClick={onClose}>
            {t('common.close')}
          </button>
        </div>

        <div className="settings-sheet__stack">
          {/* 게스트는 계정이 없어 마케팅 수신을 관리할 수 없다. 이유를 보여 준다(iOS guestNotice). */}
          {!member && (
            <p className="settings-sheet__guest-notice">{t('settings.marketingLoginRequired')}</p>
          )}
          {member && (
            <button
              type="button"
              role="switch"
              aria-checked={marketingOptIn}
              aria-busy={isSaving}
              disabled={isSaving}
              className="settings-sheet__card settings-sheet__toggle-row settings-sheet__toggle-button"
              onClick={() => void toggle()}
            >
              <span className="settings-sheet__text">
                <strong>{t('settings.marketing')}</strong>
                <span>{t('settings.marketingSubtitle')}</span>
              </span>
              <span className={`settings-sheet__switch${marketingOptIn ? ' is-on' : ''}`} aria-hidden="true">
                <span className="settings-sheet__knob" />
              </span>
            </button>
          )}
        </div>
        <ConfirmDialog
          open={saveFailed}
          title={t('settings.saveFailedTitle')}
          message={t('settings.saveFailedMessage')}
          actions={[{ label: t('common.confirm'), cancel: true, onClick: () => setSaveFailed(false) }]}
        />
      </div>
    </Sheet>
  )
}

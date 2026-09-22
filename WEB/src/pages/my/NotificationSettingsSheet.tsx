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
 * 마케팅 수신 토글은 동의 기록(consentStore)에 바로 쓴다. 시스템 알림 행은 iOS 가
 * OS 설정 딥링크였던 자리 — 웹은 브라우저가 관리하므로 안내만 남긴다(푸시는 스코프 밖).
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
          <h2>{t('알림 설정')}</h2>
          <button type="button" className="settings-sheet__close" onClick={onClose}>
            {t('닫기')}
          </button>
        </div>

        <div className="settings-sheet__stack">
          {/* 게스트는 계정이 없어 마케팅 수신을 관리할 수 없다. 이유를 보여 준다(iOS guestNotice). */}
          {!member && (
            <p className="settings-sheet__guest-notice">{t('로그인하면 마케팅 수신 설정을 관리할 수 있어요')}</p>
          )}
          {member && (
            <div className="settings-sheet__card settings-sheet__toggle-row">
              <span className="settings-sheet__text">
                <strong>{t('마케팅 정보 수신')}</strong>
                <span>{t('새 캐릭터, 이벤트 및 혜택 소식')}</span>
              </span>
              <button
                type="button"
                role="switch"
                aria-checked={marketingOptIn}
                aria-busy={isSaving}
                disabled={isSaving}
                className={`settings-sheet__switch${marketingOptIn ? ' is-on' : ''}`}
                onClick={() => void toggle()}
              >
                <span className="settings-sheet__knob" />
              </button>
            </div>
          )}

          <div className="settings-sheet__card settings-sheet__toggle-row">
            <span className="settings-sheet__text">
              <strong>{t('시스템 알림 설정')}</strong>
              <span>{t('푸시 알림 허용 여부는 브라우저 설정에서 변경')}</span>
            </span>
          </div>
        </div>
        <ConfirmDialog
          open={saveFailed}
          title={t('설정을 저장하지 못했어요')}
          message={t('변경 사항이 적용되지 않았습니다. 잠시 후 다시 시도해 주세요.')}
          actions={[{ label: t('확인'), cancel: true, onClick: () => setSaveFailed(false) }]}
        />
      </div>
    </Sheet>
  )
}

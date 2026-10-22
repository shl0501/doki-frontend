import { useState } from 'react'
import { Icon } from '../../components/Icon'
import { Sheet } from '../../components/Sheet'
import { ALL_TERMS_DOCUMENTS, termsUnavailableBody, type TermsDocumentDef } from '../../domain/termsDocuments'
import { useTermsStore } from '../../stores/termsStore'
import { useLocale } from '../../i18n/LocaleProvider'
import './SettingsSheets.css'

/**
 * 설정 > 약관 및 정책 — iOS `TermsPolicyListView` 대응.
 * 목록 → 본문을 시트 안 2단계 상태로 오간다(iOS NavigationStack 푸시). 본문은 서버 캐시 → 번들.
 */
interface TermsPolicyListSheetProps {
  open: boolean
  onClose: () => void
}

export function TermsPolicyListSheet({ open, onClose }: TermsPolicyListSheetProps) {
  const { locale, t } = useLocale()
  const [presented, setPresented] = useState<TermsDocumentDef | null>(null)
  const body = useTermsStore((state) => (
    state.locale === locale && presented ? state.bodies[presented.id] : undefined
  ))

  const close = () => {
    setPresented(null)
    onClose()
  }

  return (
    <Sheet open={open} onClose={close} detent="large">
      <div className="settings-sheet">
        <div className="settings-sheet__bar">
          {presented && (
            <button
              type="button"
              className="settings-sheet__back"
              aria-label={t('common.back')}
              onClick={() => setPresented(null)}
            >
              <Icon name="chevron_left" size={18} bold />
            </button>
          )}
          <h2>{presented ? t(presented.title) : t('settings.terms')}</h2>
          <button type="button" className="settings-sheet__close" onClick={close}>
            {t('common.close')}
          </button>
        </div>

        {presented ? (
          <div className="settings-sheet__doc">{body ?? termsUnavailableBody(presented.id, locale)}</div>
        ) : (
          <div className="settings-sheet__stack">
            {ALL_TERMS_DOCUMENTS.map((document) => (
              <button
                key={document.id}
                type="button"
                className="settings-sheet__row-btn settings-sheet__doc-row"
                onClick={() => setPresented(document)}
              >
                {t(document.title)}
                <Icon name="chevron_right" size={12} bold color="var(--secondary-text)" />
              </button>
            ))}
          </div>
        )}
      </div>
    </Sheet>
  )
}

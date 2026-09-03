import { useState } from 'react'
import { Icon } from '../../components/Icon'
import { Sheet } from '../../components/Sheet'
import { ALL_TERMS_DOCUMENTS, type TermsDocumentDef } from '../../domain/termsDocuments'
import { useTermsStore } from '../../stores/termsStore'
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
  const [presented, setPresented] = useState<TermsDocumentDef | null>(null)
  const body = useTermsStore((state) => (presented ? state.bodies[presented.id] : undefined))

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
              aria-label="뒤로"
              onClick={() => setPresented(null)}
            >
              <Icon name="chevron_left" size={18} bold />
            </button>
          )}
          <h2>{presented?.title ?? '약관 및 정책'}</h2>
          <button type="button" className="settings-sheet__close" onClick={close}>
            닫기
          </button>
        </div>

        {presented ? (
          <div className="settings-sheet__doc">{body ?? presented.body}</div>
        ) : (
          <div className="settings-sheet__stack">
            {ALL_TERMS_DOCUMENTS.map((document) => (
              <button
                key={document.id}
                type="button"
                className="settings-sheet__row-btn settings-sheet__doc-row"
                onClick={() => setPresented(document)}
              >
                {document.title}
                <Icon name="chevron_right" size={12} bold color="var(--secondary-text)" />
              </button>
            ))}
          </div>
        )}
      </div>
    </Sheet>
  )
}

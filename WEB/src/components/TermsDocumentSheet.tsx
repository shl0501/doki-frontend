import { Sheet } from './Sheet'
import { useDragScroll } from '../hooks/useDragScroll'
import { TERMS_DOCUMENTS, termsUnavailableBody, type TermsDocumentId } from '../domain/termsDocuments'
import { useTermsStore } from '../stores/termsStore'
import { useLocale } from '../i18n/LocaleProvider'
import './TermsDocumentSheet.css'

/**
 * 약관 본문을 시트로 여는 래퍼 — iOS `TermsDocumentView` 대응.
 * 동의 화면의 "보기", 로그인 화면 링크, 설정 > 약관 및 정책·개인정보 보호가 같이 쓴다.
 * 본문은 서버 캐시(termsStore) → 번들 순이다.
 */
interface TermsDocumentSheetProps {
  document: TermsDocumentId | null
  onClose: () => void
}

export function TermsDocumentSheet({ document, onClose }: TermsDocumentSheetProps) {
  const { locale, t } = useLocale()
  const bodyDrag = useDragScroll<HTMLDivElement>('y')
  const body = useTermsStore((state) => (
    state.locale === locale && document ? state.bodies[document] : undefined
  ))
  const def = document ? TERMS_DOCUMENTS[document] : null

  return (
    <Sheet
      open={def !== null}
      onClose={onClose}
      detent="large"
      viewport
      bodyScrollable={false}
    >
      {def && (
        <div className="terms-doc">
          <div className="terms-doc__bar">
            <h2>{t(def.title)}</h2>
            <button type="button" onClick={onClose}>
              {t('common.close')}
            </button>
          </div>
          <div key={`${document}-${locale}`} className="terms-doc__body" {...bodyDrag}>
            {body ?? termsUnavailableBody(def.id, locale)}
          </div>
        </div>
      )}
    </Sheet>
  )
}

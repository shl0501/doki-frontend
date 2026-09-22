import { useEffect } from 'react'
import { useDragScroll } from '../hooks/useDragScroll'
import { useLocale } from '../i18n/LocaleProvider'
import './Sheet.css'

/**
 * 아래에서 올라오는 시트. iOS `.sheet(...)` + `presentationDetents` 대응.
 *
 * 캔버스 안에 갇혀야 하므로(430px 셸) `position: absolute` 로 그린다 — fixed 를 쓰면
 * 데스크톱에서 시트만 화면 전체 폭으로 튀어나온다.
 */
interface SheetProps {
  open: boolean
  onClose: () => void
  title?: string
  /** medium=화면 절반, large=거의 전체. iOS detents 근사. */
  detent?: 'medium' | 'large' | 'auto'
  children: React.ReactNode
  /** 통화 화면처럼 어두운 톤으로 고정해야 하는 시트. */
  tone?: 'default' | 'dark'
}

export function Sheet({
  open,
  onClose,
  title,
  detent = 'medium',
  children,
  tone = 'default',
}: SheetProps) {
  const { t } = useLocale()
  const bodyDrag = useDragScroll<HTMLDivElement>('y')
  useEffect(() => {
    if (!open) return
    const onKey = (event: KeyboardEvent) => {
      if (event.key === 'Escape') onClose()
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [open, onClose])

  if (!open) return null

  return (
    <div className="sheet-root">
      <button
        type="button"
        className="sheet-scrim"
        aria-label={t('닫기')}
        onClick={onClose}
      />
      <div
        className={`sheet sheet--${detent} sheet--${tone}`}
        // 다크 톤 시트는 토큰까지 다크로 뒤집는다 — iOS .preferredColorScheme(.dark) 시트 대응.
        data-theme={tone === 'dark' ? 'dark' : undefined}
        role="dialog"
        aria-modal="true"
      >
        <div className="sheet__grabber" />
        {title && <h2 className="sheet__title">{title}</h2>}
        <div className="sheet__body" {...bodyDrag}>{children}</div>
      </div>
    </div>
  )
}

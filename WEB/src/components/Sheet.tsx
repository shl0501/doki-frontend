import { useEffect } from 'react'
import { createPortal } from 'react-dom'
import { useDragScroll } from '../hooks/useDragScroll'
import { useLocale } from '../i18n/LocaleProvider'
import './Sheet.css'

/**
 * 아래에서 올라오는 시트. iOS `.sheet(...)` + `presentationDetents` 대응.
 *
 * 캔버스 안에 갇혀야 하므로(430px 셸) `position: absolute` 로 그린다 — fixed 를 쓰면
 * 데스크톱에서 시트만 화면 전체 폭으로 튀어나온다. 다만 페이지 안에서 그대로 그리면
 * 기준이 `.app-screen`(스크롤 컨테이너)이 되어, 스크롤을 내린 채 열었을 때 시트가
 * 콘텐츠 최상단에 붙은 채 밀려 올라가 있다. 그래서 `.app-canvas` 로 포털한다 —
 * 캔버스는 항상 뷰포트 크기라 스크롤 위치와 무관하게 화면을 덮는다.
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
  /** 긴 웹 페이지에서도 브라우저 viewport를 기준으로 띄우는 시트. */
  viewport?: boolean
  /** children이 자체 스크롤 영역을 가질 때 바깥 스크롤을 끈다. */
  bodyScrollable?: boolean
}

export function Sheet({
  open,
  onClose,
  title,
  detent = 'medium',
  children,
  tone = 'default',
  viewport = false,
  bodyScrollable = true,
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

  useEffect(() => {
    if (!open || !viewport) return
    const previousOverflow = document.body.style.overflow
    document.body.style.overflow = 'hidden'
    return () => {
      document.body.style.overflow = previousOverflow
    }
  }, [open, viewport])

  if (!open) return null

  const sheet = (
    <div className={`sheet-root${viewport ? ' sheet-root--viewport' : ''}`}>
      <button
        type="button"
        className="sheet-scrim"
        aria-label={t('common.close')}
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
        {/* 제목만 있고 닫기가 없으면 그래버를 끌거나 ESC 를 알아야 닫힌다. 설정 계열 시트는
         * 자체 바에 "닫기"가 있어 title 을 쓰지 않으므로 중복되지 않는다. */}
        {title && (
          <div className="sheet__head">
            <h2 className="sheet__title">{title}</h2>
            <button type="button" className="sheet__close" onClick={onClose}>
              {t('common.close')}
            </button>
          </div>
        )}
        <div
          className={`sheet__body${bodyScrollable ? '' : ' sheet__body--contained'}`}
          {...(bodyScrollable ? bodyDrag : {})}
        >
          {children}
        </div>
      </div>
    </div>
  )

  if (viewport) return createPortal(sheet, document.body)
  // 기본 시트도 페이지 안이 아니라 캔버스로 올린다 — .app-screen(스크롤 컨테이너) 기준으로
  // 그리면 스크롤을 내린 채 열었을 때 시트가 콘텐츠 상단에 붙은 채 밀려 올라가 있다.
  const canvas = document.querySelector('.app-canvas')
  return canvas ? createPortal(sheet, canvas) : sheet
}

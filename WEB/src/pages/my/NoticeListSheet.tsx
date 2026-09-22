import { useEffect, useState } from 'react'
import { systemApi, type Notice } from '../../api/systemApi'
import { Icon } from '../../components/Icon'
import { Sheet } from '../../components/Sheet'
import { useLocale } from '../../i18n/LocaleProvider'
import './SettingsSheets.css'

/** 설정 > 공지사항 — iOS `NoticeListView` 대응. 목록에서 골라 본문으로 들어간다. 내용은 전부 서버(DB)에서 온다. */
interface NoticeListSheetProps {
  open: boolean
  onClose: () => void
}

export function NoticeListSheet({ open, onClose }: NoticeListSheetProps) {
  const { t } = useLocale()
  const [notices, setNotices] = useState<Notice[]>([])
  const [isLoaded, setIsLoaded] = useState(false)
  const [presented, setPresented] = useState<Notice | null>(null)

  useEffect(() => {
    if (!open) return
    let cancelled = false
    setIsLoaded(false)
    setPresented(null)
    void systemApi.notices().then((rows) => {
      if (cancelled) return
      setNotices(rows)
      setIsLoaded(true)
    })
    return () => {
      cancelled = true
    }
  }, [open])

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
              aria-label={t('뒤로')}
              onClick={() => setPresented(null)}
            >
              <Icon name="chevron_left" size={18} bold />
            </button>
          )}
          <h2>{t('공지사항')}</h2>
          <button type="button" className="settings-sheet__close" onClick={close}>
            {t('닫기')}
          </button>
        </div>

        {presented ? (
          <article className="settings-sheet__notice">
            <h3>{presented.title}</h3>
            <span>{presented.created_at}</span>
            <div className="settings-sheet__divider" />
            <p>{presented.body}</p>
          </article>
        ) : (
          <div className="settings-sheet__stack">
            {isLoaded && notices.length === 0 && (
              <p className="settings-sheet__empty">{t('등록된 공지가 없습니다')}</p>
            )}
            {notices.map((notice) => (
              <button
                key={notice.id}
                type="button"
                className="settings-sheet__card settings-sheet__notice-row"
                onClick={() => setPresented(notice)}
              >
                {notice.is_pinned && (
                  <Icon name="push_pin" size={11} filled bold color="var(--accent-blue)" />
                )}
                <span className="settings-sheet__text">
                  <strong>{notice.title}</strong>
                  <span>{notice.created_at}</span>
                </span>
                <Icon name="chevron_right" size={12} bold color="var(--secondary-text)" />
              </button>
            ))}
          </div>
        )}
      </div>
    </Sheet>
  )
}

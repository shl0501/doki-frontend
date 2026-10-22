import { useEffect, useState } from 'react'
import { createPortal } from 'react-dom'
import { installBar } from '../domain/installBar'
import { useLocale } from '../i18n/LocaleProvider'
import { useAppInstallStore } from '../stores/appInstallStore'
import { AppInstallCard } from './AppInstallCard'
import { Icon } from './Icon'
import './AppInstallBar.css'

/**
 * 웹을 홈 화면에 설치하라고 권하는 막대. 화면 아래에 뜬다.
 *
 * 앱 사전신청과는 별개다. 사전신청은 스토어 앱이 나오면 알려 달라는 것이고, 이건 지금 쓰는
 * 웹을 앱처럼 열 수 있게 하는 것이다.
 *
 * 설치를 약속할 수 있는 브라우저에서만 뜬다. 닫으면 한동안 다시 뜨지 않는다.
 */
export function AppInstallBar() {
  const { t } = useLocale()
  const path = useAppInstallStore((state) => state.path)
  const justInstalled = useAppInstallStore((state) => state.justInstalled)
  const install = useAppInstallStore((state) => state.install)
  const [dismissed, setDismissed] = useState(() => installBar.snoozed())
  const [showGuide, setShowGuide] = useState(false)
  const [busy, setBusy] = useState(false)

  // 방금 설치했다는 말은 잠깐만 보여 주고 치운다.
  const [doneHidden, setDoneHidden] = useState(false)
  useEffect(() => {
    if (!justInstalled) return undefined
    const timer = window.setTimeout(() => setDoneHidden(true), 6000)
    return () => window.clearTimeout(timer)
  }, [justInstalled])
  const showDone = justInstalled && !doneHidden

  useEffect(() => {
    if (!showGuide) return undefined
    const onKey = (event: KeyboardEvent) => {
      if (event.key === 'Escape') setShowGuide(false)
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [showGuide])

  if (showDone) {
    return createPortal(
      <div className="install-bar install-bar--done" role="status">
        <Icon name="check_circle" size={22} filled />
        <div className="install-bar__text">
          <strong>{t('app.install.installed')}</strong>
          <span>{t('app.install.openFromHome')}</span>
        </div>
      </div>,
      document.body,
    )
  }

  const offerable = path === 'prompt' || path === 'ios-manual' || path === 'in-app-browser'
  if (!offerable) return null

  const close = () => {
    installBar.dismiss()
    setDismissed(true)
    setShowGuide(false)
  }

  const onInstall = () => {
    // 브라우저가 설치 창을 띄워 줄 수 있으면 바로 띄운다. 아니면 방법을 안내한다.
    if (path !== 'prompt') {
      setShowGuide(true)
      return
    }
    setBusy(true)
    void install().finally(() => setBusy(false))
  }

  return createPortal(
    <>
      {!dismissed && !showGuide && (
        <div className="install-bar" role="complementary" aria-label={t('app.install.title')}>
          <img src="/images/promo/app-icon.webp" alt="" width={42} height={42} />
          <div className="install-bar__text">
            <strong>{t('app.install.barTitle')}</strong>
            <span>{t('app.install.barDescription')}</span>
          </div>
          <button type="button" className="install-bar__install" disabled={busy} onClick={onInstall}>
            {t('app.install.action')}
          </button>
          <button type="button" className="install-bar__close" aria-label={t('common.close')} onClick={close}>
            <Icon name="close" size={18} bold />
          </button>
        </div>
      )}

      {showGuide && (
        <div className="install-guide-root">
          <button
            type="button"
            className="install-guide__scrim"
            aria-label={t('common.close')}
            onClick={() => setShowGuide(false)}
          />
          <div className="install-guide" role="dialog" aria-modal="true" aria-labelledby="install-guide-title">
            <button
              type="button"
              className="install-guide__close"
              aria-label={t('common.close')}
              onClick={() => setShowGuide(false)}
            >
              <Icon name="close" size={20} bold />
            </button>
            <img src="/images/promo/app-icon.webp" alt="" width={58} height={58} />
            <h2 id="install-guide-title">{t('app.install.guideTitle')}</h2>
            <p>{t('app.install.description')}</p>
            <AppInstallCard />
            <button type="button" className="install-guide__later" onClick={close}>
              {t('app.install.dismiss')}
            </button>
          </div>
        </div>
      )}
    </>,
    document.body,
  )
}

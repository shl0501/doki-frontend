import { useState } from 'react'
import { useLocale } from '../i18n/LocaleProvider'
import { useAppInstallStore } from '../stores/appInstallStore'
import { Icon } from './Icon'
import './AppInstallCard.css'

/**
 * 웹을 홈 화면에 설치하는 길을 브라우저에 맞게 보여 준다.
 *
 * 설치를 약속할 수 없는 곳에서는 버튼을 그리지 않는다. 눌러도 아무 일이 없는 "설치" 버튼은
 * 고장으로 읽힌다 — 대신 어디서 열면 되는지를 알려 준다.
 */
export function AppInstallCard() {
  const { t } = useLocale()
  const path = useAppInstallStore((state) => state.path)
  const justInstalled = useAppInstallStore((state) => state.justInstalled)
  const install = useAppInstallStore((state) => state.install)
  const [busy, setBusy] = useState(false)
  const [copied, setCopied] = useState(false)

  if (path === 'installed') {
    if (!justInstalled) return null
    return (
      <div className="app-install app-install--done" role="status">
        <Icon name="check_circle" size={22} filled />
        <div className="app-install__text">
          <strong>{t('app.install.installed')}</strong>
          <span>{t('app.install.openFromHome')}</span>
        </div>
      </div>
    )
  }

  if (path === 'prompt') {
    return (
      <div className="app-install">
        <img src="/images/promo/app-icon.webp" alt="" width={44} height={44} />
        <div className="app-install__text">
          <strong>{t('app.install.title')}</strong>
          <span>{t('app.install.description')}</span>
        </div>
        <button
          type="button"
          className="app-install__button"
          disabled={busy}
          onClick={() => {
            setBusy(true)
            void install().finally(() => setBusy(false))
          }}
        >
          <Icon name="download" size={16} bold />
          {t('app.install.action')}
        </button>
      </div>
    )
  }

  if (path === 'ios-manual') {
    return (
      <div className="app-install app-install--steps">
        <strong>{t('app.install.iosTitle')}</strong>
        <ol>
          <li>
            <span className="app-install__step">1</span>
            <span>
              {t('app.install.iosStep1')} <Icon name="ios_share" size={16} bold className="app-install__inline" />{' '}
              {t('app.install.iosStep1Suffix')}
            </span>
          </li>
          <li>
            <span className="app-install__step">2</span>
            <span>
              <b>{t('app.install.iosStep2')}</b> <Icon name="add_box" size={16} bold className="app-install__inline" />{' '}
              {t('app.install.iosStep2Suffix')}
            </span>
          </li>
        </ol>
      </div>
    )
  }

  if (path === 'in-app-browser') {
    return (
      <div className="app-install app-install--steps">
        <strong>{t('app.install.inAppTitle')}</strong>
        <p>{t('app.install.inAppDescription')}</p>
        <button
          type="button"
          className="app-install__button app-install__button--wide"
          onClick={() => {
            const url = `${window.location.origin}/home`
            void navigator.clipboard
              ?.writeText(url)
              .then(() => setCopied(true))
              .catch(() => setCopied(false))
          }}
        >
          <Icon name={copied ? 'check' : 'content_copy'} size={16} bold />
          {copied ? t('app.install.urlCopied') : t('app.install.copyUrl')}
        </button>
      </div>
    )
  }

  return (
    <div className="app-install app-install--hint">
      <Icon name="info" size={18} />
      <span>{t('app.install.unsupportedHint')}</span>
    </div>
  )
}

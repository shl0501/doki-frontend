import { Icon } from '../../components/Icon'
import { Sheet } from '../../components/Sheet'
import { APP_VERSION } from '../../config/appVersion'
import { useRemoteString } from '../../stores/remoteConfigStore'
import { useLocale } from '../../i18n/LocaleProvider'
import './SettingsSheets.css'
import { complaintNotice, localizedBusinessInfo } from '../../domain/businessInfo'

/**
 * 설정 > 앱 정보 — iOS `AppInfoView` 대응. 버전, 사업자 정보(서버 설정), 오픈소스 라이선스.
 *
 * 오픈소스 목록은 iOS(SPM 6종)가 아니라 **웹 런타임 의존성**이다. 새 패키지를 붙이면 여기도 한 줄 더한다.
 */
const LICENSES: { name: string; license: string; url: string }[] = [
  { name: 'React', license: 'MIT', url: 'https://github.com/facebook/react' },
  { name: 'React DOM', license: 'MIT', url: 'https://github.com/facebook/react' },
  { name: 'React Router', license: 'MIT', url: 'https://github.com/remix-run/react-router' },
  { name: 'Zustand', license: 'MIT', url: 'https://github.com/pmndrs/zustand' },
]

interface AppInfoSheetProps {
  open: boolean
  onClose: () => void
}

export function AppInfoSheet({ open, onClose }: AppInfoSheetProps) {
  const { locale, t } = useLocale()
  const companyInfo = useRemoteString('company_info')
  const displayedCompanyInfo = localizedBusinessInfo(companyInfo, locale)

  return (
    <Sheet open={open} onClose={onClose} detent="large">
      <div className="settings-sheet">
        <div className="settings-sheet__bar">
          <h2>{t('앱 정보')}</h2>
          <button type="button" className="settings-sheet__close" onClick={onClose}>
            {t('닫기')}
          </button>
        </div>

        <section className="settings-sheet__section">
          <h3>{t('버전')}</h3>
          <div className="settings-sheet__card settings-sheet__toggle-row">
            <strong className="settings-sheet__row-title">{t('앱 버전')}</strong>
            <span className="settings-sheet__row-value">{APP_VERSION}</span>
          </div>
        </section>

        <section className="settings-sheet__section">
          <h3>{t('사업자 정보')}</h3>
          <div className="settings-sheet__card settings-sheet__company">{displayedCompanyInfo}</div>
          <div className="settings-sheet__card settings-sheet__company">{complaintNotice(locale)}</div>
        </section>

        <section className="settings-sheet__section">
          <h3>{t('오픈소스 라이선스')}</h3>
          <div className="settings-sheet__stack">
            {LICENSES.map((item) => (
              <a
                key={item.name}
                className="settings-sheet__card settings-sheet__notice-row settings-sheet__license"
                href={item.url}
                target="_blank"
                rel="noreferrer"
              >
                <span className="settings-sheet__text">
                  <strong>{item.name}</strong>
                  <span>{item.license}</span>
                </span>
                <Icon name="arrow_outward" size={12} bold color="var(--secondary-text)" />
              </a>
            ))}
          </div>
        </section>
      </div>
    </Sheet>
  )
}

import { Icon } from '../components/Icon'
import { useRemoteString } from '../stores/remoteConfigStore'
import { useLocale } from '../i18n/LocaleProvider'
import './ForceUpdatePage.css'

/**
 * 강제 업데이트 — iOS `ForceUpdateView` 대응. 서버 설정(`web.min_version`)보다 낮은 빌드는 여기서 막는다.
 *
 * 닫기가 없다 — 구버전이 서버와 어긋난 채 돌아다니는 걸 끊는 게 목적이다. 웹은 새로고침이 곧
 * 업데이트라 버튼이 "App Store" 대신 "새로고침"이다(`web.update_url` 이 있으면 그리로 보낸다).
 * 평소에는 min_version 을 낮게 두어 아무도 안 걸리고, 오래 열린 탭을 끊어야 하는 날 값만 올린다.
 */
export default function ForceUpdatePage() {
  const { t } = useLocale()
  const updateUrl = useRemoteString('web.update_url')

  const onUpdate = () => {
    if (updateUrl.length > 0) {
      window.location.assign(updateUrl)
      return
    }
    window.location.reload()
  }

  return (
    <div className="app-canvas force-update">
      <div className="spacer" />
      <Icon name="arrow_circle_down" size={56} filled bold className="force-update__icon" />
      <strong className="force-update__title">{t('app.forceUpdate.title')}</strong>
      <p className="force-update__body">
        {t('app.forceUpdate.message')}
        <br />
        {t('app.forceUpdate.hint')}
      </p>
      <div className="spacer" />
      <button type="button" className="force-update__cta" onClick={onUpdate}>
        {t('common.refresh')}
      </button>
    </div>
  )
}

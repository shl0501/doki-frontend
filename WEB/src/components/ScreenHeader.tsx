import { Icon } from './Icon'
import { useSafeBack } from '../hooks/useSafeBack'
import { useLocale } from '../i18n/LocaleProvider'
import './ScreenHeader.css'

/**
 * 상세 화면 공통 헤더 — 좌측 뒤로가기 + 제목 + 우측 액션.
 * iOS 의 SettingsDetailView·PlansView·MorningCallView 헤더가 같은 모양이다.
 */
interface ScreenHeaderProps {
  title: string
  subtitle?: string
  /** 안 넘기면 앱 히스토리로 돌아가고, 직접 링크에서는 화면별 부모로 안전 복귀한다. */
  onBack?: () => void
  right?: React.ReactNode
  /** 온-이미지 헤더(어두운 배경 위) */
  tone?: 'default' | 'onImage'
}

export function ScreenHeader({
  title,
  subtitle,
  onBack,
  right,
  tone = 'default',
}: ScreenHeaderProps) {
  const { t } = useLocale()
  const safeBack = useSafeBack()

  return (
    <header className={`screen-header screen-header--${tone}`}>
      <div className="screen-header__row">
        <button
          type="button"
          className="screen-header__back"
          aria-label={t('common.back')}
          onClick={() => (onBack ? onBack() : safeBack())}
        >
          <Icon name="chevron_left" size={22} bold />
        </button>
        <h1 className="screen-header__title truncate">{title}</h1>
        <div className="spacer" />
        {right}
      </div>
      {subtitle && <p className="screen-header__subtitle">{subtitle}</p>}
    </header>
  )
}

/** 온-이미지 원형 뒤로가기(탐색·프로필·숏츠 플레이어). iOS BackCircleButton 의 온이미지판. */
export function BackCircleButton({ onBack }: { onBack?: () => void }) {
  const { t } = useLocale()
  const safeBack = useSafeBack()
  return (
    <button
      type="button"
      className="icon-btn"
      aria-label={t('common.back')}
      onClick={() => (onBack ? onBack() : safeBack())}
    >
      <Icon name="chevron_left" size={20} bold />
    </button>
  )
}

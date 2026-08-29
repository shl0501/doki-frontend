import { useNavigate } from 'react-router-dom'
import { Icon } from './Icon'
import './ScreenHeader.css'

/**
 * 상세 화면 공통 헤더 — 좌측 뒤로가기 + 제목 + 우측 액션.
 * iOS 의 SettingsDetailView·PlansView·MorningCallView 헤더가 같은 모양이다.
 */
interface ScreenHeaderProps {
  title: string
  subtitle?: string
  /** 안 넘기면 `navigate(-1)`. 복귀 화면을 직접 정해야 할 때만 넘긴다. */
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
  const navigate = useNavigate()

  return (
    <header className={`screen-header screen-header--${tone}`}>
      <div className="screen-header__row">
        <button
          type="button"
          className="screen-header__back"
          aria-label="뒤로"
          onClick={() => (onBack ? onBack() : navigate(-1))}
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
  const navigate = useNavigate()
  return (
    <button
      type="button"
      className="icon-btn"
      aria-label="뒤로"
      onClick={() => (onBack ? onBack() : navigate(-1))}
    >
      <Icon name="chevron_left" size={20} bold />
    </button>
  )
}

import { Icon } from './Icon'
import { useLocale } from '../i18n/LocaleProvider'
import './PaidLockOverlay.css'

/**
 * 아직 안 산 유료 콘텐츠를 덮는 막. `AdultLockOverlay` 와 같은 자리·같은 결이다.
 *
 * 밑에 깔리는 그림은 서버가 준 **흐린 사본**이라 막을 걷어도 원본이 아니다. 이 막은 무엇을
 * 사는지(가격)와 사는 길을 보여 주는 안내다.
 *
 * compact: 격자 타일용. 자물쇠·가격 배지만 얹고 클릭은 타일 버튼이 받는다(버튼 중첩 금지).
 */
interface PaidLockOverlayProps {
  price: number
  compact?: boolean
  /** 있으면 구매 버튼을 그린다. */
  onBuy?: () => void
}

export function PaidLockOverlay({ price, compact = false, onBuy }: PaidLockOverlayProps) {
  const { t } = useLocale()

  if (compact) {
    return (
      <div className="paid-lock paid-lock--compact" aria-hidden="true">
        <span className="paid-lock__chip">
          <Icon name="lock" size={11} filled bold />
          {price}
        </span>
      </div>
    )
  }

  return (
    <div className="paid-lock">
      <span className="paid-lock__badge">
        <Icon name="lock" size={18} filled bold />
      </span>
      <strong>{t('paid.lockedTitle')}</strong>
      <span className="paid-lock__sub">{t('paid.lockedSub')}</span>
      {onBuy && (
        <button type="button" className="paid-lock__cta pressable" onClick={onBuy}>
          <Icon name="toll" size={15} filled bold />
          {price} {t('paid.creditsToView')}
        </button>
      )}
    </div>
  )
}

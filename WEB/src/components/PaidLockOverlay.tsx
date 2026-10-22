import { Icon } from './Icon'
import { useLocale } from '../i18n/LocaleProvider'
import './PaidLockOverlay.css'

/**
 * 아직 안 산 유료 콘텐츠("너에게만")를 덮는 막. `AdultLockOverlay` 와 같은 자리·같은 결이다.
 *
 * 밑에 깔리는 그림은 서버가 준 **흐린 사본**이라 막을 걷어도 원본이 아니다. 막은 그 위에
 * 한 번 더 모자이크(흐림 + 격자)를 얹고 가운데 자물쇠를 세운다 — 피드에서 무료 편 사이에
 * 끼어 나와도 "잠긴 것"이 한눈에 보여야 한다. 흐린 사본이 없는 편(서버가 썸네일을 비움)도
 * 영상 첫 프레임 대신 이 막이 덮는다.
 *
 * compact: 격자·레일 타일용. 자물쇠·"너에게만"·가격만 얹고 클릭은 타일 버튼이 받는다(버튼 중첩 금지).
 * `price` 가 없으면(상품을 못 받은 편) 가격 칩을 뺀다 — 잠금은 그대로다.
 */
interface PaidLockOverlayProps {
  price?: number | null
  compact?: boolean
  /** 있으면 구매 버튼을 그린다. */
  onBuy?: () => void
}

export function PaidLockOverlay({ price = null, compact = false, onBuy }: PaidLockOverlayProps) {
  const { t } = useLocale()

  if (compact) {
    return (
      <div className="paid-lock paid-lock--compact" aria-hidden="true">
        <span className="paid-lock__badge">
          <Icon name="lock" size={16} filled bold />
        </span>
        <span className="paid-lock__label">{t('paid.onlyForYou')}</span>
        {price !== null && price > 0 && (
          <span className="paid-lock__chip">
            <Icon name="toll" size={11} filled bold />
            {price}
          </span>
        )}
      </div>
    )
  }

  return (
    <div className="paid-lock">
      <span className="paid-lock__badge">
        <Icon name="lock" size={18} filled bold />
      </span>
      <span className="paid-lock__label">{t('paid.onlyForYou')}</span>
      <strong>{t('paid.lockedTitle')}</strong>
      <span className="paid-lock__sub">{t('paid.lockedSub')}</span>
      {onBuy && price !== null && (
        <button type="button" className="paid-lock__cta pressable" onClick={onBuy}>
          <Icon name="toll" size={15} filled bold />
          {price} {t('paid.creditsToView')}
        </button>
      )}
    </div>
  )
}

import { Icon } from '../components/Icon'
import { Sheet } from '../components/Sheet'
import type { CallAction } from '../api/types'
import { ACTION_PRICE_TIERS } from '../config/constants'
import './CallActionSheet.css'

/**
 * 행동 시트. iOS `VideoCallView.actionSheet` 대응.
 *
 * 카드는 **모자이크(블러) 처리된 미리보기 + 가격 배지**다 — 해금 UI 의 자리이고,
 * 지금은 눌러도 크레딧이 빠지지 않는다(가격도 로컬 tier 표에서 나온다).
 *
 * 미리보기는 `<video muted autoplay loop>` 를 블러로 덮는다. 카드가 17개까지 가는
 * 캐릭터가 있어서, 시트가 열려 있을 때만 마운트한다(Sheet 가 닫히면 통째로 사라진다).
 */
interface CallActionSheetProps {
  open: boolean
  actions: CallAction[]
  onClose: () => void
  onPick: (action: CallAction) => void
}

/** 임의 가격(행동별 고정) — 추후 백엔드 해금 값으로 교체. iOS `priceFor` 와 같은 식. */
function priceFor(action: CallAction): number {
  return ACTION_PRICE_TIERS[Math.abs(action.id) % ACTION_PRICE_TIERS.length]
}

export function CallActionSheet({ open, actions, onClose, onPick }: CallActionSheetProps) {
  return (
    <Sheet open={open} onClose={onClose} title="행동" detent="medium" tone="dark">
      {actions.length === 0 ? (
        <div className="action-sheet__empty">
          <Icon name="auto_fix_high" size={34} />
          <p className="action-sheet__empty-title">아직 준비된 행동이 없어요</p>
          <p className="action-sheet__empty-sub">이 캐릭터의 고유 행동은 곧 추가될 예정이에요</p>
        </div>
      ) : (
        <div className="action-sheet__grid">
          {actions.map((action) => (
            <button
              key={action.id}
              type="button"
              className="action-card"
              onClick={() => onPick(action)}
            >
              <span className="action-card__preview">
                <video src={action.url} muted autoPlay loop playsInline preload="metadata" />
                <span className="action-card__mask" />
                <span className="action-card__price">
                  <Icon name="diamond" size={9} filled bold />
                  {priceFor(action)}
                </span>
              </span>
              <span className="action-card__label truncate">{action.label}</span>
            </button>
          ))}
        </div>
      )}
    </Sheet>
  )
}

import { Sheet } from '../../components/Sheet'
import { creditPackages } from '../../config/sampleData'
import { formatNumber } from '../../domain/korean'
import './RechargeSheet.css'

/**
 * 크레딧 충전 시트. iOS `SettingsView.rechargeSheet` 대응.
 *
 * **결제는 붙어 있지 않다.** iOS 도 카드를 누르면 로컬 잔액만 올린다 —
 * 실제 결제 흐름이 생기면 `onPurchase` 만 그 호출로 바꾸면 화면은 그대로다.
 */
interface RechargeSheetProps {
  open: boolean
  balance: number
  onClose: () => void
  onPurchase: (credits: number) => void
}

export function RechargeSheet({ open, balance, onClose, onPurchase }: RechargeSheetProps) {
  return (
    <Sheet open={open} onClose={onClose} title="크레딧 충전" detent="medium">
      <div className="recharge">
        <p className="recharge__balance">보유 {formatNumber(balance)} 크레딧</p>

        <div className="recharge__grid">
          {creditPackages.map((pack) => (
            <button
              key={pack.id}
              type="button"
              className="recharge__card"
              onClick={() => onPurchase(pack.credits)}
            >
              <strong>{formatNumber(pack.credits)}</strong>
              <span className="recharge__unit">크레딧</span>
              <span className="recharge__price">{pack.price}</span>
              {pack.badge && <span className="recharge__badge">{pack.badge}</span>}
            </button>
          ))}
        </div>
      </div>
    </Sheet>
  )
}

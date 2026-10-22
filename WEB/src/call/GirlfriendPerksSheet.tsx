import { Icon } from '../components/Icon'
import { Sheet } from '../components/Sheet'
import { useLocale } from '../i18n/LocaleProvider'
import './GirlfriendPerksSheet.css'

/**
 * 여자친구가 되면 무엇이 열리는지 보여주는 시트 — iOS `GirlfriendPerksSheet` 대응.
 *
 * 잠긴 기능을 눌렀을 때 띄운다 — '왜 안 되지'라고 느끼는 그 순간이 혜택을 읽을 마음이 가장 큰
 * 지점이다. 평소 화면에 상시 노출하면 광고가 된다. 관계를 올리는 유일한 수단이 통화라 여기서 바로 이어 준다.
 */
interface GirlfriendPerksSheetProps {
  open: boolean
  characterName: string
  onStartCall: () => void
  onClose: () => void
}

const PERKS = [
  { icon: 'chat_bubble', title: 'call.perks.chatTitle', detail: 'call.perks.chatDetail' },
  { icon: 'videocam', title: 'call.perks.videoTitle', detail: 'call.perks.videoDetail' },
  { icon: 'auto_awesome', title: 'call.perks.actionTitle', detail: 'call.perks.actionDetail' },
]

export function GirlfriendPerksSheet({ open, characterName, onStartCall, onClose }: GirlfriendPerksSheetProps) {
  const { t } = useLocale()
  return (
    <Sheet open={open} onClose={onClose} detent="medium" tone="dark">
      <div className="perks">
        <div className="perks__head">
          <Icon name="favorite" size={30} filled bold className="perks__heart" />
          <h2>{t('call.perks.title', { name: characterName })}</h2>
        </div>

        <div className="perks__list">
          {PERKS.map((perk) => (
            <div key={perk.title} className="perks__row">
              <span className="perks__icon">
                <Icon name={perk.icon} size={15} filled bold />
              </span>
              <span className="perks__text">
                <strong>{t(perk.title)}</strong>
                <span>{t(perk.detail)}</span>
              </span>
            </div>
          ))}
        </div>

        <div className="spacer" />

        <div className="perks__actions">
          <button type="button" className="cta-call" onClick={onStartCall}>
            <Icon name="videocam" size={14} filled bold />
            {t('call.perks.startCall')}
          </button>
          <button type="button" className="perks__later" onClick={onClose}>
            {t('common.later')}
          </button>
        </div>
      </div>
    </Sheet>
  )
}

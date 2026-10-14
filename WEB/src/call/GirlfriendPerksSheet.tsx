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
  { icon: 'chat_bubble', title: '앱에서 언제든 채팅해요', detail: '텍스트 채팅과 모닝콜은 앱에서 쓸 수 있어요' },
  { icon: 'videocam', title: '더 많은 통화 영상', detail: '여자친구에게만 보여주는 모습이 열려요' },
  { icon: 'auto_awesome', title: '특별한 행동', detail: '둘만 할 수 있는 행동이 늘어나요' },
]

export function GirlfriendPerksSheet({ open, characterName, onStartCall, onClose }: GirlfriendPerksSheetProps) {
  const { locale, t } = useLocale()
  return (
    <Sheet open={open} onClose={onClose} detent="medium" tone="dark">
      <div className="perks">
        <div className="perks__head">
          <Icon name="favorite" size={30} filled bold className="perks__heart" />
          <h2>{locale === 'ko-KR' ? `${characterName}의 여자친구가 되면` : locale === 'ja-JP' ? `${characterName}の恋人になると` : locale === 'hi-IN' ? `${characterName} के पार्टनर बनने पर` : locale === 'es-ES' ? `Cuando seas pareja de ${characterName}` : `When you become ${characterName}'s partner`}</h2>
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
            {t('통화로 관계 쌓으러 가기')}
          </button>
          <button type="button" className="perks__later" onClick={onClose}>
            {t('나중에')}
          </button>
        </div>
      </div>
    </Sheet>
  )
}

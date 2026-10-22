import { Icon } from '../../components/Icon'
import { Sheet } from '../../components/Sheet'
import { useLocale } from '../../i18n/LocaleProvider'

/**
 * 여자친구가 되기 전에, **살 수 없는**(무료) "너에게만" 글을 누르면 뜨는 안내.
 *
 * 예전에는 탭 자체가 "여자친구가 되면 보여줄게" 문구뿐이라 무엇이 기다리는지도 몰랐다.
 * 이제 탭에는 흐린 미리보기 격자가 보이고, 칸을 누르면 여기서 여는 조건(여자친구 단계)과
 * 관계를 올리는 길(통화)을 함께 알려 준다.
 *
 * 유료 글은 여기로 오지 않는다 — 웹(2026-10-07)은 여자친구가 아니어도 사면 열리므로
 * 곧바로 구매 시트(PaidContentSheet)로 간다.
 *
 * 미리보기는 서버가 준 **흐린 사본**만 쓴다 — 원본·선명한 축소본은 서버가 애초에 안 준다.
 */
interface GirlfriendGateSheetProps {
  open: boolean
  /** 서버가 준 흐린 미리보기. 없으면 무늬만 깐다. */
  previewUrl: string | null
  callEnabled: boolean
  onClose: () => void
  onStartCall: () => void
}

export function GirlfriendGateSheet({
  open,
  previewUrl,
  callEnabled,
  onClose,
  onStartCall,
}: GirlfriendGateSheetProps) {
  const { t } = useLocale()

  return (
    <Sheet open={open} onClose={onClose} detent="auto" tone="dark">
      <div className="gf-gate">
        <div className="gf-gate__preview">
          {previewUrl ? (
            <img src={previewUrl} alt="" draggable={false} />
          ) : (
            <div className="gf-gate__preview-fallback" />
          )}
          <span className="gf-gate__preview-lock">
            <Icon name="lock" size={20} filled bold />
          </span>
        </div>

        <span className="gf-gate__badge">
          <Icon name="favorite" size={11} filled />
          {t('common.girlfriendOnly')}
        </span>

        <h2 className="gf-gate__title">
          {t('profile.gate.title')}
        </h2>
        <p className="gf-gate__body">
          {t('profile.gate.opensWhenGirlfriend')}
          <br />
          {t('profile.gate.buildByCalls')}
        </p>

        <button
          type="button"
          className="gf-gate__cta pressable"
          disabled={!callEnabled}
          onClick={onStartCall}
        >
          <Icon name={callEnabled ? 'favorite' : 'videocam_off'} size={16} filled />
          {t(callEnabled ? 'profile.gate.cta' : 'call.preparing')}
        </button>
        <button type="button" className="gf-gate__close" onClick={onClose}>
          {t('common.close')}
        </button>
      </div>
    </Sheet>
  )
}

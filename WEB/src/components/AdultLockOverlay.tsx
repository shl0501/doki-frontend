import { Icon } from './Icon'
import { useLocale } from '../i18n/LocaleProvider'
import { useAudienceStore } from '../stores/audienceStore'
import './AdultLockOverlay.css'

/**
 * 성인인증 전의 ADULT 콘텐츠를 덮는 흐림 막(모자이크).
 *
 * 항목을 숨기는 대신 그 위를 가린다 — 무엇이 있는지는 보이고, 인증으로 안내한다.
 * 소비(재생·통화·좋아요)는 서버 게이트가 별도로 막으므로 이 막은 안내 장치다.
 *
 * compact: 격자 타일용. 배지만 얹고 클릭은 타일 버튼이 처리한다(버튼 중첩 금지).
 */
interface AdultLockOverlayProps {
  compact?: boolean
  /** 있으면 인증 버튼을 그린다. 없으면 안내 문구까지만. */
  onVerify?: () => void
}

export function AdultLockOverlay({ compact = false, onVerify }: AdultLockOverlayProps) {
  const { t } = useLocale()
  // 접속 지역에 따라 안내가 다르다 — 국내 본인인증 · 해외 18세 이상 확인 · 차단 지역.
  const gate = useAudienceStore((state) => state.adultGate)

  if (compact) {
    // 배지만 있으면 왜 가려졌는지 눌러 봐야 안다. 한 줄 안내를 같이 둔다.
    return (
      <div className="adult-lock adult-lock--compact" aria-hidden="true">
        <span className="adult-lock__hint">{t(gate === 'underage' ? 'adultGate.underage' : gate === 'blocked' ? 'adultGate.blocked.lockTitle' : gate === 'self_declare' ? 'adultGate.selfDeclare.lockTitle' : 'adultGate.verifyRequired')}</span>
      </div>
    )
  }

  return (
    <div className="adult-lock">
      <strong>
        {gate === 'underage'
          ? t('adultGate.underage')
          : gate === 'blocked'
          ? t('adultGate.blocked.lockTitle')
          : gate === 'self_declare'
            ? t('adultGate.selfDeclare.lockTitle')
            : t('adultGate.verifyToView')}
      </strong>
      {onVerify && gate !== 'blocked' && gate !== 'underage' && (
        <button type="button" className="adult-lock__cta pressable" onClick={onVerify}>
          <Icon name="verified_user" size={14} filled bold />
          {gate === 'self_declare' ? t('adultGate.selfDeclare.cta') : t('adultGate.verifyCta')}
        </button>
      )}
    </div>
  )
}

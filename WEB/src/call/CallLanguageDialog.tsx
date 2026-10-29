import { ConfirmDialog } from '../components/ConfirmDialog'
import { callLanguageTarget, type VoiceLanguageUnavailable } from '../domain/callVoiceLanguage'
import type { AppLocale } from '../i18n/locale'
import { useLocale } from '../i18n/LocaleProvider'

interface CallLanguageDialogProps {
  block: VoiceLanguageUnavailable
  /** 캐릭터 이름. 비었으면 "영상통화"로 부른다. */
  name: string
  switching: boolean
  onSwitch: (next: AppLocale) => void
  onLeave: () => void
}

/**
 * "이 언어로는 아직 통화할 수 없어요" — 통화할 수 있는 언어로 바꾸고 다시 걸게 한다.
 * 통화 화면(서버 409)과 연결 전(프로필 `call_locales`)이 같은 안내를 쓴다.
 */
export function CallLanguageDialog({ block, name, switching, onSwitch, onLeave }: CallLanguageDialogProps) {
  const { t } = useLocale()
  const target = callLanguageTarget(block.available)
  const message = t(target ? 'callLanguage.messageSwitch' : 'callLanguage.message', {
    name: name || t('common.videoCall'),
    lang: target?.name ?? '',
  })
  return (
    <ConfirmDialog
      open
      title={t('callLanguage.title')}
      message={message}
      actions={[
        ...(target
          ? [{
              label: switching ? t('common.processing') : t('callLanguage.switch', { lang: target.name }),
              onClick: () => onSwitch(target.appLocale),
            }]
          : []),
        { label: t('call.leave'), cancel: true, onClick: onLeave },
      ]}
    />
  )
}

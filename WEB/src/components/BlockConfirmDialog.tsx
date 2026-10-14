import { ConfirmDialog } from './ConfirmDialog'
import { useLocale } from '../i18n/LocaleProvider'

/**
 * 캐릭터 차단 확인 — iOS `ProfileView`/`ShortsView` 의 차단 confirmationDialog 문구 고정판.
 * 차단하면 탐색·숏츠·대화 목록에서 그 캐릭터가 빠진다(서버가 거른다).
 */
interface BlockConfirmDialogProps {
  open: boolean
  characterName: string | null
  onConfirm: () => void
  onCancel: () => void
}

export function BlockConfirmDialog({ open, characterName, onConfirm, onCancel }: BlockConfirmDialogProps) {
  const { locale, t } = useLocale()
  const name = characterName && characterName.length > 0
    ? characterName
    : locale === 'ko-KR' ? '이 캐릭터' : locale === 'ja-JP' ? 'このキャラクター' : locale === 'hi-IN' ? 'यह किरदार' : locale === 'es-ES' ? 'Este personaje' : 'This character'
  return (
    <ConfirmDialog
      open={open}
      title={locale === 'ko-KR' ? `${name}을(를) 차단할까요?` : locale === 'ja-JP' ? `${name}をブロックしますか？` : locale === 'hi-IN' ? `${name} को ब्लॉक करें?` : locale === 'es-ES' ? `¿Bloquear a ${name}?` : `Block ${name}?`}
      message={locale === 'ko-KR' ? '차단하면 이 캐릭터의 콘텐츠와 대화가\n더 이상 보이지 않아요.\n설정 > 차단 목록에서 해제할 수 있어요.' : locale === 'ja-JP' ? 'ブロックすると、このキャラクターのコンテンツや会話は\n表示されなくなります。\n設定 > ブロックリストから解除できます。' : locale === 'hi-IN' ? 'इस किरदार का कंटेंट और बातचीत\nअब नहीं दिखेगी।\nसेटिंग > ब्लॉक किए गए खाते में जाकर अनब्लॉक कर सकते हैं।' : locale === 'es-ES' ? 'El contenido y las conversaciones de este personaje\nya no aparecerán.\nPuedes desbloquearlo en Configuración > Cuentas bloqueadas.' : "This character's content and conversations\nwill no longer appear.\nYou can unblock them in Settings > Blocked accounts."}
      actions={[
        { label: t('차단'), destructive: true, onClick: onConfirm },
        { label: t('취소'), cancel: true, onClick: onCancel },
      ]}
    />
  )
}

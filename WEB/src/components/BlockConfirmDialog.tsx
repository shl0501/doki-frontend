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
  const { t } = useLocale()
  const name = characterName && characterName.length > 0 ? characterName : t('common.thisCharacter')
  return (
    <ConfirmDialog
      open={open}
      title={t('common.blockConfirm.title', { name })}
      message={t('common.blockConfirm.message')}
      actions={[
        { label: t('common.block'), destructive: true, onClick: onConfirm },
        { label: t('common.cancel'), cancel: true, onClick: onCancel },
      ]}
    />
  )
}

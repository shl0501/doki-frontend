import { ConfirmDialog } from './ConfirmDialog'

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
  const name = characterName && characterName.length > 0 ? characterName : '이 캐릭터'
  return (
    <ConfirmDialog
      open={open}
      title={`${name}을(를) 차단할까요?`}
      message={'차단하면 이 캐릭터의 콘텐츠와 대화가\n더 이상 보이지 않아요.\n설정 > 차단 목록에서 해제할 수 있어요.'}
      actions={[
        { label: '차단', destructive: true, onClick: onConfirm },
        { label: '취소', cancel: true, onClick: onCancel },
      ]}
    />
  )
}

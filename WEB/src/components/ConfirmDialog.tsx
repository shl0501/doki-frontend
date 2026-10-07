import './ConfirmDialog.css'

/**
 * iOS `.alert(title, message) { Button… }` 대응 모달.
 *
 * 버튼이 하나면 알림, 둘이면 확인이다. iOS alert 처럼 세로로 쌓고 마지막 버튼이 취소 자리다.
 * `AccountSettingsSheet` 에 인라인돼 있던 마크업을 승격시킨 것이라 그쪽 다이얼로그도 이걸 쓴다.
 */
export interface ConfirmDialogAction {
  label: string
  onClick: () => void
  /** 로그아웃·탈퇴처럼 되돌릴 수 없는 동작 — urgentRed */
  destructive?: boolean
  /** 요청 처리 중에는 중복 제출·취소를 막는다. */
  disabled?: boolean
  /** 스크림 탭·Esc 가 이 버튼을 누른 것으로 친다. */
  cancel?: boolean
}

interface ConfirmDialogProps {
  open: boolean
  title: string
  message?: string
  actions: ConfirmDialogAction[]
}

export function ConfirmDialog({ open, title, message, actions }: ConfirmDialogProps) {
  if (!open) return null
  const cancel = actions.find((action) => action.cancel)

  return (
    <div className="confirm-dialog-root" role={cancel ? 'dialog' : 'alertdialog'} aria-modal="true">
      {cancel ? (
        <button type="button" className="confirm-dialog__scrim" aria-label={cancel.label} disabled={cancel.disabled} onClick={cancel.onClick} />
      ) : (
        <div className="confirm-dialog__scrim" />
      )}
      <div className="confirm-dialog">
        <strong>{title}</strong>
        {message && <p>{message}</p>}
        {actions.map((action) => (
          <button
            key={action.label}
            type="button"
            className={action.destructive ? 'is-destructive' : undefined}
            disabled={action.disabled}
            onClick={action.onClick}
          >
            {action.label}
          </button>
        ))}
      </div>
    </div>
  )
}

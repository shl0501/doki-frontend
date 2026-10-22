import { useEffect, useId, useRef } from 'react'
import { createPortal } from 'react-dom'
import { Icon } from '../../components/Icon'
import { useDragScroll } from '../../hooks/useDragScroll'
import { useLocale } from '../../i18n/LocaleProvider'
import './ProfileIntroDialog.css'

interface ProfileIntroDialogProps {
  name: string
  description: string
  onClose: () => void
}

/** 웹에서는 소개 버튼 한 번으로 본문을 바로 읽는다. 사진 플립은 한 번 더 누르게 했다. */
export function ProfileIntroDialog({ name, description, onClose }: ProfileIntroDialogProps) {
  const { t } = useLocale()
  const dialog = useRef<HTMLDialogElement>(null)
  const titleId = useId()
  const bodyDrag = useDragScroll<HTMLDivElement>('y')
  const backdropPressed = useRef(false)

  useEffect(() => {
    const node = dialog.current
    if (!node) return
    const trigger = document.activeElement
    node.showModal()
    return () => {
      node.close()
      if (trigger instanceof HTMLElement && trigger.isConnected) trigger.focus({ preventScroll: true })
    }
  }, [])

  return createPortal(
    <dialog
      ref={dialog}
      className="profile-intro-dialog"
      aria-labelledby={titleId}
      onCancel={(event) => {
        event.preventDefault()
        onClose()
      }}
      onPointerDown={(event) => {
        backdropPressed.current = event.target === event.currentTarget
      }}
      onClick={(event) => {
        if (backdropPressed.current && event.target === event.currentTarget) onClose()
        backdropPressed.current = false
      }}
    >
      <div className="profile-intro-dialog__content">
        <header className="profile-intro-dialog__header">
          <div>
            <p>{t('profile.intro')}</p>
            <h2 id={titleId}>{name}</h2>
          </div>
          <button type="button" className="profile-intro-dialog__close" aria-label={t('profile.introCloseAria')} onClick={onClose}>
            <Icon name="close" size={20} />
          </button>
        </header>
        <div className="profile-intro-dialog__body" {...bodyDrag}>
          <p>{description.trim() || t('profile.introEmpty')}</p>
        </div>
      </div>
    </dialog>,
    document.body,
  )
}

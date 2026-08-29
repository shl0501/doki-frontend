import { useToastStore } from '../stores/toastStore'
import { Icon } from './Icon'
import './Toast.css'

/**
 * 화면 아래 캡슐 토스트. iOS `SwipeView.chatLockedToast` 의 모양 그대로.
 *
 * AppShell 에 한 번만 놓고 store 를 통해 띄운다 — 화면마다 오버레이를 만들면
 * 캔버스 안 위치가 제각각이 된다.
 */
export function Toast() {
  const message = useToastStore((state) => state.message)
  const icon = useToastStore((state) => state.icon)
  const seq = useToastStore((state) => state.seq)

  if (!message) return null

  return (
    <div className="toast" key={seq} role="status">
      {icon && <Icon name={icon} size={13} filled bold />}
      <span>{message}</span>
    </div>
  )
}

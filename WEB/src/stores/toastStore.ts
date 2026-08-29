import { create } from 'zustand'
import { TOAST_DURATION_MS } from '../config/constants'

/**
 * 화면 아래에서 잠깐 뜨는 알림. iOS 의 `chatLockedToast` 같은 것들이 여기로 모인다.
 *
 * 전역 store 인 이유는 토스트를 띄우는 곳(스와이프 카드·프로필 버튼)과 그리는 곳
 * (AppShell)이 항상 다르기 때문이다. 화면마다 오버레이를 다시 만들면 캔버스 안에서
 * 위치가 제각각이 된다.
 */
interface ToastState {
  message: string | null
  /** Material Symbols 이름. 없으면 글자만 띄운다. */
  icon: string | null
  /** 같은 토스트가 연달아 떠도 애니메이션이 다시 돌게 하는 카운터. */
  seq: number
  show: (message: string, icon?: string) => void
  hide: () => void
}

let timer: number | null = null

export const useToastStore = create<ToastState>((set) => ({
  message: null,
  icon: null,
  seq: 0,

  show: (message, icon) => {
    if (timer !== null) window.clearTimeout(timer)
    set((state) => ({ message, icon: icon ?? null, seq: state.seq + 1 }))
    timer = window.setTimeout(() => {
      timer = null
      set({ message: null, icon: null })
    }, TOAST_DURATION_MS)
  },

  hide: () => {
    if (timer !== null) window.clearTimeout(timer)
    timer = null
    set({ message: null, icon: null })
  },
}))

/** 훅 밖(이벤트 핸들러 등)에서도 부를 수 있게 열어 둔다. */
export const showToast = (message: string, icon?: string) =>
  useToastStore.getState().show(message, icon)

import { create } from 'zustand'
import { installPath, type InstallPath } from '../domain/appInstall'

/**
 * 홈 화면 설치(PWA) 상태.
 *
 * 브라우저의 설치 신호(`beforeinstallprompt`)는 화면이 뜨기 전에 한 번 오고 다시 오지 않는다.
 * 그래서 React 가 뜨기 전에 `installAppInstallListeners()` 로 먼저 귀를 대고, 받은 신호를
 * 여기 들고 있다가 버튼을 누를 때 쓴다.
 */

/** 표준에 아직 없는 이벤트라 타입이 lib.dom 에 없다. */
interface BeforeInstallPromptEvent extends Event {
  prompt: () => Promise<void>
  userChoice: Promise<{ outcome: 'accepted' | 'dismissed' }>
}

export type InstallResult = 'accepted' | 'dismissed' | 'unavailable'

interface AppInstallState {
  path: InstallPath
  /** 방금 이 브라우저에서 설치를 마쳤다. */
  justInstalled: boolean
  install: () => Promise<InstallResult>
}

let deferred: BeforeInstallPromptEvent | null = null

function isStandalone(): boolean {
  try {
    if (window.matchMedia('(display-mode: standalone)').matches) return true
    // iOS Safari 는 display-mode 대신 이 값을 쓴다.
    return (navigator as Navigator & { standalone?: boolean }).standalone === true
  } catch {
    return false
  }
}

function currentPath(): InstallPath {
  return installPath({
    userAgent: navigator.userAgent,
    maxTouchPoints: navigator.maxTouchPoints ?? 0,
    standalone: isStandalone(),
    promptAvailable: deferred !== null,
  })
}

export const useAppInstallStore = create<AppInstallState>((set) => ({
  path: typeof window === 'undefined' ? 'unsupported' : currentPath(),
  justInstalled: false,

  install: async () => {
    const event = deferred
    if (!event) return 'unavailable'
    // 신호는 한 번만 쓸 수 있다. 거절해도 같은 신호로 다시 띄울 수 없다.
    deferred = null
    try {
      await event.prompt()
      const { outcome } = await event.userChoice
      set({ path: currentPath() })
      return outcome
    } catch {
      set({ path: currentPath() })
      return 'unavailable'
    }
  },
}))

let listening = false

/** 앱을 띄우기 전에 한 번 부른다. */
export function installAppInstallListeners(): void {
  if (listening || typeof window === 'undefined') return
  listening = true

  window.addEventListener('beforeinstallprompt', (event) => {
    // 브라우저가 제멋대로 띄우는 작은 설치 막대를 막고, 우리 버튼에서 띄운다.
    event.preventDefault()
    deferred = event as BeforeInstallPromptEvent
    useAppInstallStore.setState({ path: currentPath() })
  })

  window.addEventListener('appinstalled', () => {
    deferred = null
    useAppInstallStore.setState({ path: 'installed', justInstalled: true })
  })
}

/**
 * 서비스 워커를 올린다. 배포된 빌드에서만 — 개발 서버에서는 화면 이동을 가로채 HMR 과 엉킨다.
 * 실패해도 앱은 그대로 돈다. 설치와 오프라인 안내만 못 쓴다.
 */
export function registerServiceWorker(): void {
  if (!import.meta.env.PROD) return
  if (typeof navigator === 'undefined' || !('serviceWorker' in navigator)) return
  window.addEventListener('load', () => {
    navigator.serviceWorker.register('/sw.js').catch(() => {
      /* 지원하지 않거나 막힌 브라우저 */
    })
  })
}

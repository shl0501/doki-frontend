/*
 * 테마 컨트롤러.
 *
 * 기본은 라이트(iOS AppTheme 패리티). 웹에서는 공용 토글로 바꿀 수 있고 선택은
 * localStorage 에 저장한다. 콘솔의 `window.__setTheme('dark')` 도 계속 지원한다.
 */

export type AppThemeName = 'light' | 'dark'

const STORAGE_KEY = 'dokilabs.theme'
const CHANGE_EVENT = 'dokilabs:theme-change'
const META_COLOR: Record<AppThemeName, string> = { light: '#f8f9fb', dark: '#0b0c0f' }

function readStored(): AppThemeName {
  try {
    const raw = localStorage.getItem(STORAGE_KEY)
    return raw === 'dark' ? 'dark' : 'light'
  } catch {
    return 'light'
  }
}

function apply(theme: AppThemeName) {
  document.documentElement.dataset.theme = theme
  const meta = document.querySelector('meta[name="theme-color"]')
  if (meta) meta.setAttribute('content', META_COLOR[theme])
  window.dispatchEvent(new CustomEvent<AppThemeName>(CHANGE_EVENT, { detail: theme }))
}

export function getTheme(): AppThemeName {
  return document.documentElement.dataset.theme === 'dark' ? 'dark' : 'light'
}

export function subscribeTheme(listener: (theme: AppThemeName) => void): () => void {
  const onChange = (event: Event) => {
    listener((event as CustomEvent<AppThemeName>).detail)
  }
  window.addEventListener(CHANGE_EVENT, onChange)
  return () => window.removeEventListener(CHANGE_EVENT, onChange)
}

export function setTheme(theme: AppThemeName) {
  try {
    localStorage.setItem(STORAGE_KEY, theme)
  } catch {
    /* Safari 프라이빗 모드 등 — 세션 한정 전환으로 동작 */
  }
  apply(theme)
}

export function initTheme() {
  const param = new URLSearchParams(window.location.search).get('theme')
  if (param === 'dark' || param === 'light') {
    setTheme(param)
    return
  }
  apply(readStored())
}

declare global {
  interface Window {
    __setTheme?: (theme: AppThemeName) => void
  }
}
window.__setTheme = setTheme

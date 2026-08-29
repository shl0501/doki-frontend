/*
 * 테마 컨트롤러.
 *
 * 기본은 라이트(iOS AppTheme 패리티). iOS 에는 테마 토글 UI 가 없으므로 웹에도 넣지 않는다 —
 * 저장 플래그(localStorage)와 부트 시 1회 읽는 `?theme=` 쿼리 파람만 지원한다.
 * 콘솔에서 `window.__setTheme('dark')` 로도 전환할 수 있다.
 */

export type AppThemeName = 'light' | 'dark'

const STORAGE_KEY = 'dokilabs.theme'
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

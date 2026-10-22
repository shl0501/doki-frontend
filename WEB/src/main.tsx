import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import { createBrowserRouter, RouterProvider } from 'react-router-dom'
import App from './App'
import './theme/global.css'
import { loadRuntimeConfig } from './config/env'
import { initTheme } from './theme/theme'
import { installChunkRecovery } from './config/chunkRecovery'
import { PageErrorBoundary } from './components/PageErrorBoundary'
import { LocaleProvider } from './i18n/LocaleProvider'
import { setMissingKeyHandler } from './i18n/locale'
import { installAppInstallListeners, registerServiceWorker } from './stores/appInstallStore'

installChunkRecovery()
// 개발 빌드에서만 사전에 없는 번역 키를 콘솔과 `window.__missingI18n` 에 모은다.
if (import.meta.env.DEV) {
  const missingKeys = new Set<string>()
  Object.assign(window, { __missingI18n: missingKeys })
  setMissingKeyHandler((key) => {
    console.error('[i18n] missing', key)
    missingKeys.add(key)
  })
}
// 설치 신호는 화면이 뜨기 전에 한 번 오고 다시 오지 않는다. 먼저 귀를 댄다.
installAppInstallListeners()
registerServiceWorker()

async function bootstrap(): Promise<void> {
  initTheme()

  const container = document.getElementById('root')
  if (!container) throw new Error('#root 를 찾을 수 없습니다.')

  // 첫 렌더 전에 한 번 — 로그인 화면이 소셜 키를 동기적으로 읽는다. 실패해도 빈 설정으로 그린다.
  await loadRuntimeConfig()

  // 데이터 라우터를 쓰면 통화처럼 손실이 있는 화면이 브라우저 POP(뒤로/앞으로)도
  // 일반 navigate와 같은 방식으로 차단할 수 있다. 실제 화면 라우트와 URL은 App이 그대로 맡는다.
  const router = createBrowserRouter([
    {
      path: '*',
      element: (
        <PageErrorBoundary>
          <App />
        </PageErrorBoundary>
      ),
    },
  ])

  createRoot(container).render(
    <StrictMode>
      <LocaleProvider>
        <RouterProvider router={router} />
      </LocaleProvider>
    </StrictMode>,
  )
}

void bootstrap()

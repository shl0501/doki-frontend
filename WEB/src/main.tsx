import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import { BrowserRouter } from 'react-router-dom'
import App from './App'
import './theme/global.css'
import { loadRuntimeConfig } from './config/env'
import { initTheme } from './theme/theme'
import { installChunkRecovery } from './config/chunkRecovery'
import { PageErrorBoundary } from './components/PageErrorBoundary'

installChunkRecovery()

async function bootstrap(): Promise<void> {
  initTheme()

  const container = document.getElementById('root')
  if (!container) throw new Error('#root 를 찾을 수 없습니다.')

  // 첫 렌더 전에 한 번 — 로그인 화면이 소셜 키를 동기적으로 읽는다. 실패해도 빈 설정으로 그린다.
  await loadRuntimeConfig()

  createRoot(container).render(
    <StrictMode>
      <BrowserRouter>
        <PageErrorBoundary>
          <App />
        </PageErrorBoundary>
      </BrowserRouter>
    </StrictMode>,
  )
}

void bootstrap()

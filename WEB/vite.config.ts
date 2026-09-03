import { readFileSync } from 'node:fs'
import { defineConfig, loadEnv } from 'vite'
import react from '@vitejs/plugin-react'

/** package.json 의 version — iOS CFBundleShortVersionString 자리. 강제 업데이트 게이트가 비교한다. */
const APP_VERSION: string = (JSON.parse(readFileSync(new URL('./package.json', import.meta.url), 'utf8')) as { version?: string }).version ?? '0.0.0'

/**
 * dev 프록시가 필수인 이유:
 *
 * backend2(:8000)는 CORS_ORIGINS 설정이 있지만, streaming-gateway(:8090)와
 * audio-bridge(:8099)에는 브라우저용 CORS 허용이 우리 오리진에 맞춰져 있지
 * 않거나 아예 없다. 그래서 셋을 모두 같은 오리진으로 끌어온다.
 * (배포에서는 CloudFront 가 같은 일을 한다 — /api, /gateway behavior.)
 *
 * `/api` 는 rewrite 하지 않는다 — backend2 의 실제 경로가 `/api/v1/...` 이라
 * 접두어가 그대로 살아야 한다. gateway/bridge 는 접두어가 우리가 붙인 것이므로 벗긴다.
 *
 * voice-service 프록시는 없다 — 발화 접수는 서버 사슬(api → chat-svc → voice)이
 * 하고 브라우저는 voice 를 직접 부르지 않는다. 로컬에서 소리를 들으려면 로컬
 * chat-svc 에 RQC_TTS_BASE_URL 을 채워 서버 경로를 그대로 태운다.
 */
export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, process.cwd(), '')
  const apiTarget = process.env.API_PROXY_TARGET || env.API_PROXY_TARGET || 'http://127.0.0.1:8000'
  const gatewayTarget =
    process.env.GATEWAY_PROXY_TARGET || env.GATEWAY_PROXY_TARGET || 'http://127.0.0.1:8090'
  const bridgeTarget =
    process.env.BRIDGE_PROXY_TARGET || env.BRIDGE_PROXY_TARGET || 'http://127.0.0.1:8099'
  return {
    plugins: [react()],
    define: {
      __APP_VERSION__: JSON.stringify(APP_VERSION),
    },
    server: {
      port: 5173,
      proxy: {
        '/api': {
          target: apiTarget,
          changeOrigin: true,
        },
        '/gateway': {
          target: gatewayTarget,
          changeOrigin: true,
          rewrite: (p) => p.replace(/^\/gateway/, ''),
        },
        '/bridge': {
          target: bridgeTarget,
          changeOrigin: true,
          rewrite: (p) => p.replace(/^\/bridge/, ''),
        },
      },
    },
  }
})

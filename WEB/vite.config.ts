import { defineConfig, loadEnv } from 'vite'
import react from '@vitejs/plugin-react'

/**
 * dev 프록시가 필수인 이유:
 *
 * backend2(:8000)는 CORS_ORIGINS 설정이 있지만, streaming-gateway(:8090)와
 * voice-service(:8787), audio-bridge(:8099)에는 브라우저용 CORS 허용이 우리
 * 오리진에 맞춰져 있지 않거나 아예 없다. 그래서 네 대상을 모두 같은 오리진으로 끌어온다.
 *
 * `/api` 는 rewrite 하지 않는다 — backend2 의 실제 경로가 `/api/v1/...` 이라
 * 접두어가 그대로 살아야 한다. gateway/bridge/voice 는 접두어가 우리가 붙인 것이므로 벗긴다.
 *
 * `/voice` 는 voice-service 제품 API 다. Bearer 토큰(VOICE_API_TOKEN)이 필요한데,
 * 토큰을 브라우저 번들에 실으면 노출이므로 **프록시가 서버 사이드에서 주입**한다.
 * (chat-svc/apps/poc-web 의 localLiveProxy 와 같은 수법.)
 */
export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, process.cwd(), '')
  const apiTarget = process.env.API_PROXY_TARGET || env.API_PROXY_TARGET || 'http://127.0.0.1:8000'
  const gatewayTarget =
    process.env.GATEWAY_PROXY_TARGET || env.GATEWAY_PROXY_TARGET || 'http://127.0.0.1:8090'
  const bridgeTarget =
    process.env.BRIDGE_PROXY_TARGET || env.BRIDGE_PROXY_TARGET || 'http://127.0.0.1:8099'
  const voiceTarget =
    process.env.VOICE_PROXY_TARGET || env.VOICE_PROXY_TARGET || 'http://127.0.0.1:8787'
  const voiceHeaders = env.VOICE_API_TOKEN
    ? { Authorization: `Bearer ${env.VOICE_API_TOKEN}` }
    : undefined
  return {
    plugins: [react()],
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
        '/voice': {
          target: voiceTarget,
          changeOrigin: true,
          rewrite: (p) => p.replace(/^\/voice/, ''),
          headers: voiceHeaders,
        },
      },
    },
  }
})

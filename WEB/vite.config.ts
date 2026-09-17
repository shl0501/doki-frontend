import { readFileSync } from 'node:fs'
import type { IncomingMessage, ServerResponse } from 'node:http'
import { defineConfig, loadEnv } from 'vite'
import type { Plugin } from 'vite'
import react from '@vitejs/plugin-react'
import { RUNTIME_CONFIG_KEYS } from './src/config/runtimeConfig.ts'

/** package.json 의 version — iOS CFBundleShortVersionString 자리. 강제 업데이트 게이트가 비교한다. */
const APP_VERSION: string = (JSON.parse(readFileSync(new URL('./package.json', import.meta.url), 'utf8')) as { version?: string }).version ?? '0.0.0'

/**
 * dev 프록시가 필수인 이유:
 *
 * backend2(:8000)는 CORS_ORIGINS 설정이 있지만, streaming-gateway(:8090)에는
 * 브라우저용 CORS 허용이 우리 오리진에 맞춰져 있지 않거나 아예 없다. 그래서 둘을
 * 같은 오리진으로 끌어온다. (배포에서는 CloudFront 가 같은 일을 한다 — /api, /gateway behavior.)
 * 오디오 다리(:8099)는 iOS 0f4b819 와 함께 걷어냈다.
 *
 * `/api` 는 rewrite 하지 않는다 — backend2 의 실제 경로가 `/api/v1/...` 이라
 * 접두어가 그대로 살아야 한다. gateway 는 접두어가 우리가 붙인 것이므로 벗긴다.
 *
 * voice-service 프록시는 없다 — 발화 접수는 서버 사슬(api → chat-svc → voice)이
 * 하고 브라우저는 voice 를 직접 부르지 않는다. 로컬에서 소리를 들으려면 로컬
 * chat-svc 에 RQC_TTS_BASE_URL 을 채워 서버 경로를 그대로 태운다.
 */
/**
 * 런타임 설정(`/config.json`)을 dev 서버가 만들어 준다.
 *
 * 배포에서는 CD 가 `.env` 레포 `<env>/frontend/.env` 를 `serving/<env>/config.json` 으로 게시하고,
 * 번들에는 아무 값도 굽지 않는다(번들은 환경 무관 한 벌). 로컬은 정적 서빙이 아니라 vite dev 서버라
 * 같은 모양을 process.env(compose env_file → `.env/local/frontend/.env`)로 응답한다. `apply: 'serve'`
 * 라 빌드에는 등록조차 안 되고 `dist/config.json` 은 생기지 않는다.
 */
function runtimeConfigServer(env: Record<string, string>): Plugin {
  const handler = (req: IncomingMessage, res: ServerResponse, next: () => void) => {
    if ((req.url ?? '').split('?')[0] !== '/config.json') return next()
    const body = Object.fromEntries(RUNTIME_CONFIG_KEYS.map((key) => [key, process.env[key] ?? env[key] ?? '']))
    res.setHeader('Content-Type', 'application/json; charset=utf-8')
    res.setHeader('Cache-Control', 'no-store')
    res.end(JSON.stringify(body))
  }
  return {
    name: 'dokilabs:runtime-config',
    apply: 'serve',
    configureServer(server) {
      server.middlewares.use(handler)
    },
    configurePreviewServer(server) {
      server.middlewares.use(handler)
    },
  }
}

export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, process.cwd(), '')
  const apiTarget = process.env.API_PROXY_TARGET || env.API_PROXY_TARGET || 'http://127.0.0.1:8000'
  const followupClipTarget =
    process.env.FOLLOWUP_CLIP_PROXY_TARGET || env.FOLLOWUP_CLIP_PROXY_TARGET || ''
  const gatewayTarget =
    process.env.GATEWAY_PROXY_TARGET || env.GATEWAY_PROXY_TARGET || 'http://127.0.0.1:8090'
  return {
    plugins: [react(), runtimeConfigServer(env)],
    define: {
      __APP_VERSION__: JSON.stringify(APP_VERSION),
    },
    server: {
      port: 5173,
      proxy: {
        ...(followupClipTarget
          ? {
              '^/api/v1/characters/\\d+/followup-clip': {
                target: followupClipTarget,
                changeOrigin: true,
              },
            }
          : {}),
        '/api': {
          target: apiTarget,
          changeOrigin: true,
        },
        '/gateway': {
          target: gatewayTarget,
          changeOrigin: true,
          rewrite: (p) => p.replace(/^\/gateway/, ''),
        },
      },
    },
  }
})

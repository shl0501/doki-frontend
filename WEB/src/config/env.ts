/**
 * 런타임 설정 한 곳. iOS `AppConfig.swift` 대응.
 *
 * 값은 빌드에 굽지 않는다. `main.tsx` 가 첫 렌더 전에 `loadRuntimeConfig()` 를 한 번 await 해
 * `/config.json` 을 읽고 아래 live binding 에 채운다 — 배포에서는 CD 가 `.env` 레포
 * `<env>/frontend/.env` 를 게시한 파일이고, 로컬에서는 vite dev 서버가 process.env 로 만들어 준다.
 * 소비처(`api/client.ts`, `api/socialLogin.ts` 등)는 전부 함수 안에서 늦게 읽으므로 그대로다.
 *
 * 두 대상(backend2·gateway)의 주소를 여기서만 정한다.
 * dev 에서는 전부 빈 접두어(same-origin) + vite proxy 로 간다 — gateway 에는
 * CORS 미들웨어가 없어서 브라우저가 직접 부를 수 없기 때문이다.
 *
 * 오디오 다리(`/bridge`)는 없다 — iOS 0f4b819 가 다리를 걷어냈고, 발화 접수는 서버 사슬
 * (api → chat-svc → voice-svc, 내부망)이 한다. 남은 발화 판단은 게이트웨이 `GET /api/sessions`
 * 의 busy/queue_len 으로 한다(`call/rtc/rtcVoiceSession.ts`).
 */

import { EMPTY_RUNTIME_CONFIG, classifyConfigResponse, parseRuntimeConfig } from './runtimeConfig'

function trimTrailingSlash(value: string): string {
  return value.endsWith('/') ? value.slice(0, -1) : value
}

/** backend2. 빈 문자열이면 same-origin(`/api/...`)이고 dev proxy 또는 CloudFront 가 받는다. */
export let API_BASE_URL = ''

/** WebRTC 게이트웨이. dev proxy 또는 CloudFront의 동일 출처 `/gateway` behavior를 탄다. */
export const GATEWAY_BASE_URL = '/gateway'

/** 구글 GIS 웹 클라이언트 ID. 비어 있으면 구글 버튼이 뜨지 않는다. */
export let GOOGLE_WEB_CLIENT_ID = ''

/** 카카오 JavaScript 키. 비어 있으면 카카오 버튼이 뜨지 않는다. */
export let KAKAO_JS_KEY = ''

/** 포트원 V2 공개 식별값. API Secret·웹훅 Secret은 절대 config.json에 싣지 않는다. */
export let PORTONE_STORE_ID = ''
export let PORTONE_PAYMENT_CHANNEL_KEY = ''
/** TEST/LIVE. 비어 있으면 기존 개발 사이트의 TEST 안내를 유지한다. */
export let PORTONE_PAYMENT_CHANNEL_TYPE = ''
export let PORTONE_IDENTITY_CHANNEL_KEY = ''

const CONFIG_PATH = '/config.json'
const CONFIG_TIMEOUT_MS = 5_000

/**
 * `/config.json` 을 읽어 설정을 채운다. 실패(없음·SPA 폴백 HTML·형식 오류·타임아웃)는 빈 설정으로
 * 이어진다 — 소셜 버튼 없는 게스트 모드. 흰 화면을 만들지 않는다. 사유는 콘솔에만 남긴다.
 */
export async function loadRuntimeConfig(): Promise<void> {
  let config = EMPTY_RUNTIME_CONFIG
  try {
    const res = await fetch(CONFIG_PATH, {
      cache: 'no-store',
      signal: AbortSignal.timeout(CONFIG_TIMEOUT_MS),
    })
    const kind = classifyConfigResponse(res.status, res.headers.get('content-type'))
    if (kind !== 'ok') throw new Error(`${CONFIG_PATH} ${kind} (HTTP ${res.status})`)
    config = parseRuntimeConfig(await res.json())
  } catch (error) {
    console.warn(`[config] ${CONFIG_PATH} 을 읽지 못해 빈 설정으로 시작한다 — 소셜 로그인 비활성`, error)
  }
  API_BASE_URL = trimTrailingSlash(config.API_BASE_URL)
  GOOGLE_WEB_CLIENT_ID = config.GOOGLE_WEB_CLIENT_ID
  KAKAO_JS_KEY = config.KAKAO_JS_KEY
  PORTONE_STORE_ID = config.PORTONE_STORE_ID
  PORTONE_PAYMENT_CHANNEL_KEY = config.PORTONE_PAYMENT_CHANNEL_KEY
  PORTONE_PAYMENT_CHANNEL_TYPE = config.PORTONE_PAYMENT_CHANNEL_TYPE
  PORTONE_IDENTITY_CHANNEL_KEY = config.PORTONE_IDENTITY_CHANNEL_KEY
}

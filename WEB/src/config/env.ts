/**
 * 런타임 설정 한 곳. iOS `AppConfig.swift` 대응.
 *
 * 두 대상(backend2·gateway)의 주소를 여기서만 정한다.
 * dev 에서는 전부 빈 접두어(same-origin) + vite proxy 로 간다 — gateway 에는
 * CORS 미들웨어가 없어서 브라우저가 직접 부를 수 없기 때문이다.
 *
 * 오디오 다리(`/bridge`)는 없다 — iOS 0f4b819 가 다리를 걷어냈고, 발화 접수는 서버 사슬
 * (api → chat-svc → voice-svc, 내부망)이 한다. 남은 발화 판단은 게이트웨이 `GET /api/sessions`
 * 의 busy/queue_len 으로 한다(`call/rtc/rtcVoiceSession.ts`).
 */

function trimTrailingSlash(value: string): string {
  return value.endsWith('/') ? value.slice(0, -1) : value
}

/** backend2. 빈 문자열이면 same-origin(`/api/...`)이고 dev proxy 가 받는다. */
export const API_BASE_URL = trimTrailingSlash(import.meta.env.VITE_API_BASE_URL ?? '')

/** WebRTC 게이트웨이. dev proxy 가 `/gateway` 접두어를 벗겨 8090 으로 넘긴다. */
export const GATEWAY_BASE_URL = '/gateway'

export const GOOGLE_WEB_CLIENT_ID = import.meta.env.VITE_GOOGLE_WEB_CLIENT_ID ?? ''
export const KAKAO_JS_KEY = import.meta.env.VITE_KAKAO_JS_KEY ?? ''

export const hasGoogleLogin = () => GOOGLE_WEB_CLIENT_ID.length > 0
export const hasKakaoLogin = () => KAKAO_JS_KEY.length > 0

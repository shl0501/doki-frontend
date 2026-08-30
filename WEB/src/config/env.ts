/**
 * 런타임 설정 한 곳. iOS `AppConfig.swift` 대응.
 *
 * 세 대상(backend2·gateway·bridge)의 주소를 여기서만 정한다.
 * dev 에서는 전부 빈 접두어(same-origin) + vite proxy 로 간다 — gateway/bridge 에는
 * CORS 미들웨어가 없어서 브라우저가 직접 부를 수 없기 때문이다.
 */

function trimTrailingSlash(value: string): string {
  return value.endsWith('/') ? value.slice(0, -1) : value
}

/** backend2. 빈 문자열이면 same-origin(`/api/...`)이고 dev proxy 가 받는다. */
export const API_BASE_URL = trimTrailingSlash(import.meta.env.VITE_API_BASE_URL ?? '')

/** WebRTC 게이트웨이. dev proxy 가 `/gateway` 접두어를 벗겨 8090 으로 넘긴다. */
export const GATEWAY_BASE_URL = '/gateway'

/** 음성 다리(audio-bridge). `/bridge` 접두어를 벗겨 8099 로 간다. 롤백 경로 전용. */
export const BRIDGE_BASE_URL = '/bridge'

// voice-service 는 외부에 노출되지 않는다 — 발화 접수는 tts_client_id 를 받은 서버
// 사슬(api → chat-svc → voice-svc, 내부망)이 하고, 브라우저가 직접 부르지 않는다.

/**
 * TTS 전달 경로.
 *
 * - `pull`(기본): bridge 없이 서버 사슬이 발화를 접수한다 — 앱은 대화 턴에
 *   tts_client_id 만 싣는다. 게이트웨이가 세션의 client_id 통역표
 *   (rtcgw:client:{id})를 Redis 에 게시하고, voice-service(DELIVERY_MODE=pull)가
 *   그걸 읽어 cue 를 발행한다 — 앱이 bridge 에 회선을 등록할 일이 없다.
 * - `bridge`: iOS 원본 방식. audio-bridge(:8099)의 /session·/speak 를 쓴다.
 */
export const TTS_DELIVERY: 'pull' | 'bridge' =
  import.meta.env.VITE_TTS_DELIVERY === 'bridge' ? 'bridge' : 'pull'

export const GOOGLE_WEB_CLIENT_ID = import.meta.env.VITE_GOOGLE_WEB_CLIENT_ID ?? ''
export const KAKAO_JS_KEY = import.meta.env.VITE_KAKAO_JS_KEY ?? ''

/**
 * 발화 감지를 bridge 폴링으로도 병행할지.
 *
 * 기본 경로는 AnalyserNode RMS 하나다(브라우저는 실제로 나가는 PCM 을 잴 수 있어서
 * iOS 처럼 추정할 이유가 없다). iOS 패리티 확인이 필요할 때만 켠다.
 */
export const SPEECH_BRIDGE_POLL = import.meta.env.VITE_SPEECH_BRIDGE_POLL === '1'

export const hasGoogleLogin = () => GOOGLE_WEB_CLIENT_ID.length > 0
export const hasKakaoLogin = () => KAKAO_JS_KEY.length > 0

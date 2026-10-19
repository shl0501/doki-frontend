/**
 * 런타임 설정(`/config.json`)의 형태와 해석. 순수 모듈 — fetch·DOM 없음(node --test 로 검증).
 *
 * 값의 정본은 .env 레포 `<env>/frontend/.env` 이고, 배포에서는 CD(deployments `deploy_web`)가
 * 그 파일을 `serving/<env>/config.json` 으로 게시한다. 로컬에서는 vite dev 서버가 process.env 로
 * 같은 모양을 만들어 준다(`vite.config.ts`). 번들에는 아무 값도 굽지 않는다 — 번들은 환경 무관
 * 한 벌이고, 환경별 값은 실행 시점에 붙는다.
 *
 * 키 이름은 파일 KEY 그대로다(중간 명명층 없음). 키를 더하면 deployments 의 `WEB_PUBLIC_KEYS`
 * 허용 목록에도 넣어야 게시된다 — 이 파일은 브라우저에 공개되므로 공개 가능한 값만 둔다.
 */

export const RUNTIME_CONFIG_KEYS = [
  'API_BASE_URL',
  'GOOGLE_WEB_CLIENT_ID',
  'KAKAO_JS_KEY',
  'PORTONE_STORE_ID',
  'PORTONE_PAYMENT_CHANNEL_KEY',
  'PORTONE_PAYMENT_CHANNEL_TYPE',
  'PORTONE_IDENTITY_CHANNEL_KEY',
] as const

export type RuntimeConfigKey = (typeof RUNTIME_CONFIG_KEYS)[number]
export type RuntimeConfig = Record<RuntimeConfigKey, string>

/** 설정을 못 받았을 때의 값 — 소셜 로그인 없이 same-origin 게스트 모드. */
export const EMPTY_RUNTIME_CONFIG: RuntimeConfig = Object.freeze({
  API_BASE_URL: '',
  GOOGLE_WEB_CLIENT_ID: '',
  KAKAO_JS_KEY: '',
  PORTONE_STORE_ID: '',
  PORTONE_PAYMENT_CHANNEL_KEY: '',
  PORTONE_PAYMENT_CHANNEL_TYPE: '',
  PORTONE_IDENTITY_CHANNEL_KEY: '',
})

/**
 * 게시본을 해석한다. 없는 키는 빈 문자열(dev 는 API_BASE_URL 이 없다 — same-origin), 모르는 키는
 * 무시한다. 객체가 아니거나 값이 문자열이 아니면 throw — 잘못 게시된 파일을 조용히 삼키지 않는다.
 */
export function parseRuntimeConfig(input: unknown): RuntimeConfig {
  if (typeof input !== 'object' || input === null || Array.isArray(input)) {
    throw new Error('config.json 이 객체가 아니다')
  }
  const record = input as Record<string, unknown>
  const config: Record<string, string> = {}
  for (const key of RUNTIME_CONFIG_KEYS) {
    const value = record[key]
    if (value === undefined) {
      config[key] = ''
      continue
    }
    if (typeof value !== 'string') {
      throw new Error(`config.json 의 ${key} 가 문자열이 아니다`)
    }
    config[key] = value
  }
  return config as RuntimeConfig
}

export type ConfigResponseKind = 'ok' | 'http-error' | 'not-json'

/**
 * 응답을 분류한다. CloudFront 가 SPA 폴백(403/404 → 200 index.html)을 하므로 파일이 없으면
 * 200 + text/html 이 온다 — content-type 을 보지 않으면 JSON 파싱 예외로 새어 나간다.
 */
export function classifyConfigResponse(status: number, contentType: string | null): ConfigResponseKind {
  if (status < 200 || status >= 300) return 'http-error'
  if (!contentType || !contentType.toLowerCase().includes('application/json')) return 'not-json'
  return 'ok'
}

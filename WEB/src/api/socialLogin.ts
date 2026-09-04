import { GOOGLE_WEB_CLIENT_ID, KAKAO_JS_KEY } from '../config/env'

/**
 * 웹 소셜 로그인 어댑터.
 *
 * **provider 인터페이스로 둔 이유**: 애플(Service ID 필요)이나 네이버가 추가될 때
 * 화면을 안 고치고 이 파일에 구현 하나만 더 붙이면 되게 하기 위해서다.
 * iOS 는 provider 마다 별도 Service 클래스 + AuthManager 메서드가 짝을 이뤄
 * 하나 늘 때마다 세 곳을 고쳐야 했다.
 *
 * 각 provider 는 SDK 를 **필요할 때** 불러온다 — 키가 없으면 스크립트조차 붙지 않는다.
 */

export type SocialProviderId = 'google' | 'kakao'

export interface SocialProvider {
  id: SocialProviderId
  /** 키가 설정돼 있는가. false 면 화면에서 버튼을 감춘다. */
  isConfigured: () => boolean
}

/* --------------------------- 스크립트 로더 -------------------------- */

const loading = new Map<string, Promise<void>>()

function loadScript(src: string): Promise<void> {
  const existing = loading.get(src)
  if (existing) return existing

  const task = new Promise<void>((resolve, reject) => {
    const script = document.createElement('script')
    script.src = src
    script.async = true
    script.defer = true
    script.onload = () => resolve()
    script.onerror = () => reject(new Error(`${src} 를 불러오지 못했습니다.`))
    document.head.append(script)
  })
  loading.set(src, task)
  return task
}

/* ------------------------------ Google ----------------------------- */

interface GoogleCredentialResponse {
  credential?: string
}

interface GoogleAccountsId {
  initialize: (config: {
    client_id: string
    callback: (response: GoogleCredentialResponse) => void
    ux_mode?: string
    auto_select?: boolean
  }) => void
  renderButton: (parent: HTMLElement, options: Record<string, unknown>) => void
}

declare global {
  interface Window {
    google?: { accounts?: { id?: GoogleAccountsId } }
    Kakao?: {
      isInitialized: () => boolean
      init: (key: string) => void
      Auth: {
        authorize: (options: {
          redirectUri: string
          state?: string
          prompt?: 'login' | 'none' | 'create' | 'select_account'
        }) => void
        setAccessToken?: (token: string) => void
      }
    }
  }
}

type GoogleCredentialHandler = (idToken: string) => void

/**
 * GIS 는 전역 싱글턴이다. `initialize` 는 페이지 수명 동안 한 번만 부르고, 콜백은 이 참조를
 * 거쳐 **가장 최근에 버튼을 그린 쪽**으로 위임한다. 화면이 사라지면 null 로 돌아간다.
 */
let currentGoogleHandler: GoogleCredentialHandler | null = null
let googleInitialized = false

function ensureGoogleInitialized(api: GoogleAccountsId): void {
  if (googleInitialized) return
  googleInitialized = true
  api.initialize({
    client_id: GOOGLE_WEB_CLIENT_ID,
    callback: (response) => {
      if (!response.credential) return
      currentGoogleHandler?.(response.credential)
    },
    auto_select: false,
  })
}

/**
 * GIS 버튼을 그린다. 팝업/원탭 대신 **공식 버튼**을 쓰는 이유는 브라우저 정책 때문이다 —
 * 직접 만든 버튼에서 `prompt()` 를 부르면 서드파티 쿠키가 막힌 환경에서 조용히 실패한다.
 *
 * 몇 번 불려도 마지막 호출이 이긴다 — StrictMode 의 이중 effect 나 빠른 재진입에서 두 호출이
 * 같은 슬롯을 두고 겹칠 수 있어서다. 그리기 전에 슬롯을 비우고, 정리 함수는 DOM 을 건드리지
 * 않는다(언마운트되면 슬롯 자체가 사라진다). 정리 함수는 핸들러가 아직 자기 것일 때만 해제한다.
 */
export const googleProvider: SocialProvider & {
  renderButton: (
    container: HTMLElement,
    onCredential: GoogleCredentialHandler,
  ) => Promise<() => void>
} = {
  id: 'google',
  isConfigured: () => GOOGLE_WEB_CLIENT_ID.length > 0,

  renderButton: async (container, onCredential) => {
    if (!GOOGLE_WEB_CLIENT_ID) return () => {}
    await loadScript('https://accounts.google.com/gsi/client')

    const api = window.google?.accounts?.id
    if (!api) return () => {}

    ensureGoogleInitialized(api)
    currentGoogleHandler = onCredential

    container.replaceChildren()
    api.renderButton(container, {
      type: 'standard',
      theme: 'filled_white',
      size: 'large',
      shape: 'pill',
      text: 'continue_with',
      locale: 'ko',
      width: Math.round(container.getBoundingClientRect().width) || 320,
    })

    return () => {
      if (currentGoogleHandler === onCredential) currentGoogleHandler = null
    }
  },
}

/* ------------------------------- Kakao ----------------------------- */

const KAKAO_STATE_KEY = 'dokilabs.kakaoState'

/**
 * 카카오는 두 걸음이다.
 *   ① `Kakao.Auth.authorize` 가 카카오로 보냈다가 `?code=` 를 달고 돌아온다.
 *   ② 그 code 를 kauth 토큰 엔드포인트에서 access_token 으로 바꾼다.
 *
 * ②를 브라우저에서 하는 이유는 이 앱에 자체 백엔드 콜백이 없어서다. JS 키로 여는
 * public client 흐름이라 client_secret 이 필요 없다(개발자콘솔에서 secret 을
 * '사용 안 함'으로 둬야 한다 — 켜져 있으면 이 교환이 401 로 막힌다).
 *
 * 로그아웃은 우리 세션(localStorage)만 지운다. kauth.kakao.com 의 카카오계정 쿠키는
 * 카카오 것이라 우리가 못 지우고, 그게 남아 있으면 `authorize` 가 화면 없이 같은 계정으로
 * 바로 code 를 내준다. 그래서 `prompt: 'select_account'` 로 계정 선택 화면을 띄운다 —
 * 카카오 세션이 없으면 평소 로그인 화면이고, 카카오톡 인앱 브라우저에서도 동작한다
 * (`'login'` 은 인앱에서 미지원이라 쓰지 않는다).
 */
export const kakaoProvider: SocialProvider & {
  authorize: () => Promise<void>
  exchangeCode: (code: string, state: string | null) => Promise<string | null>
  redirectUri: () => string
} = {
  id: 'kakao',
  isConfigured: () => KAKAO_JS_KEY.length > 0,

  redirectUri: () => `${window.location.origin}/login`,

  authorize: async () => {
    if (!KAKAO_JS_KEY) return
    await loadScript('https://t1.kakaocdn.net/kakao_js_sdk/2.7.2/kakao.min.js')
    const kakao = window.Kakao
    if (!kakao) throw new Error('카카오 SDK 를 불러오지 못했습니다.')
    if (!kakao.isInitialized()) kakao.init(KAKAO_JS_KEY)

    // CSRF 방지용 state. 돌아왔을 때 같은 값인지 확인한다.
    const state = crypto.randomUUID()
    try {
      window.sessionStorage.setItem(KAKAO_STATE_KEY, state)
    } catch {
      /* 저장 못 해도 흐름은 이어진다 — 검증만 건너뛴다 */
    }
    kakao.Auth.authorize({
      redirectUri: kakaoProvider.redirectUri(),
      state,
      prompt: 'select_account',
    })
  },

  exchangeCode: async (code, state) => {
    if (!KAKAO_JS_KEY) return null

    let expected: string | null = null
    try {
      expected = window.sessionStorage.getItem(KAKAO_STATE_KEY)
      window.sessionStorage.removeItem(KAKAO_STATE_KEY)
    } catch {
      expected = null
    }
    if (expected && state && expected !== state) return null

    const body = new URLSearchParams({
      grant_type: 'authorization_code',
      client_id: KAKAO_JS_KEY,
      redirect_uri: kakaoProvider.redirectUri(),
      code,
    })

    const response = await fetch('https://kauth.kakao.com/oauth/token', {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded;charset=utf-8' },
      body,
    })
    if (!response.ok) return null
    const payload = (await response.json()) as { access_token?: string }
    return payload.access_token ?? null
  },
}

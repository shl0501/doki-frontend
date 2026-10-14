import { apiFetch } from './client'
import type { AuthSession } from './types'

/** iOS `AuthAPI.swift` 대응. 네 provider 가 모두 같은 응답 모양이다. */
export const authApi = {
  /** 카드사 심사용 아이디 계정. 서버에 계정이 없으면 404로 닫힌다. */
  signInWithId: (loginId: string, password: string) =>
    apiFetch<AuthSession>('/api/v1/auth/review', {
      method: 'POST', body: { login_id: loginId, password }, auth: 'none',
    }),
  /** POST /api/v1/auth/guest */
  signInAsGuest: () =>
    apiFetch<AuthSession>('/api/v1/auth/guest', { method: 'POST', body: {}, auth: 'none' }),

  /** POST /api/v1/auth/google — GIS 가 준 credential(id_token) */
  exchangeGoogleIdToken: (idToken: string) =>
    apiFetch<AuthSession>('/api/v1/auth/google', {
      method: 'POST',
      body: { id_token: idToken },
      auth: 'none',
    }),

  /** POST /api/v1/auth/kakao — kauth 토큰 교환으로 받은 access_token */
  exchangeKakaoToken: (accessToken: string) =>
    apiFetch<AuthSession>('/api/v1/auth/kakao', {
      method: 'POST',
      body: { access_token: accessToken },
      auth: 'none',
    }),

  /** POST /api/v1/auth/kakao/code — 웹 콜백의 인가 코드는 서버에서 토큰으로 교환한다. */
  exchangeKakaoCode: (code: string, redirectUri: string) =>
    apiFetch<AuthSession>('/api/v1/auth/kakao/code', {
      method: 'POST',
      body: { code, redirect_uri: redirectUri },
      auth: 'none',
    }),

  /** POST /api/v1/auth/apple — 웹은 Service ID 가 필요해 아직 화면에 없다(계획 §소셜 로그인). */
  exchangeAppleIdToken: (idToken: string) =>
    apiFetch<AuthSession>('/api/v1/auth/apple', {
      method: 'POST',
      body: { id_token: idToken },
      auth: 'none',
    }),
}

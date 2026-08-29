import { create } from 'zustand'
import { authApi } from '../api/authApi'
import { guestSession } from '../api/guestSession'
import { tokenStore } from '../api/tokenStore'
import type { AuthMember, AuthSession } from '../api/types'

/**
 * iOS `AuthManager.swift` 대응.
 *
 * `status` 하나로 상태를 표현한다 — iOS 는 `isAuthenticated`/`isGuest`/`isLoading` 세 불리언이라
 * "로그인도 게스트도 아닌" 중간 상태가 표현 가능했다. 웹은 그 조합을 아예 못 만들게 한다.
 */
export type AuthStatus = 'booting' | 'guest' | 'member' | 'signedOut'

interface AuthState {
  status: AuthStatus
  member: AuthMember | null
  isNewUser: boolean
  isLoading: boolean
  errorMessage: string | null

  bootstrap: () => void
  continueAsGuest: () => Promise<void>
  loginWithGoogle: (idToken: string) => Promise<boolean>
  loginWithKakao: (accessToken: string) => Promise<boolean>
  signOut: () => void
  clearError: () => void
  /** 멤버 토큰이 만료돼 게스트로 조용히 강등될 때. */
  demoteToGuest: () => void
}

function applySession(session: AuthSession): void {
  tokenStore.save(session, false)
}

export const useAuthStore = create<AuthState>((set) => ({
  status: 'booting',
  member: null,
  isNewUser: false,
  isLoading: false,
  errorMessage: null,

  bootstrap: () => {
    const token = tokenStore.accessToken
    if (token && !tokenStore.isGuest) {
      set({
        status: 'member',
        member: tokenStore.member,
        isNewUser: tokenStore.isNewUser,
      })
      return
    }
    if (tokenStore.isGuest) {
      set({ status: 'guest', member: null })
      // 이전 실행에서 게스트로 들어왔지만 토큰이 없는 경우 보충한다.
      void guestSession.ensure()
      return
    }
    set({ status: 'signedOut', member: null })
  },

  continueAsGuest: async () => {
    set({ errorMessage: null, isLoading: true })
    tokenStore.isGuest = true
    // 대화 목록·이력 API 는 토큰이 없으면 401 이라 게스트도 세션을 발급받는다.
    await guestSession.ensure()
    set({ status: 'guest', member: null, isNewUser: false, isLoading: false })
  },

  loginWithGoogle: async (idToken) => {
    set({ isLoading: true, errorMessage: null })
    try {
      const session = await authApi.exchangeGoogleIdToken(idToken)
      applySession(session)
      set({
        status: 'member',
        member: session.member,
        isNewUser: session.is_new_user,
        isLoading: false,
      })
      return true
    } catch (error) {
      set({
        isLoading: false,
        errorMessage: error instanceof Error ? error.message : 'Google 로그인 인증에 실패했습니다.',
      })
      return false
    }
  },

  loginWithKakao: async (accessToken) => {
    set({ isLoading: true, errorMessage: null })
    try {
      const session = await authApi.exchangeKakaoToken(accessToken)
      applySession(session)
      set({
        status: 'member',
        member: session.member,
        isNewUser: session.is_new_user,
        isLoading: false,
      })
      return true
    } catch (error) {
      set({
        isLoading: false,
        errorMessage: error instanceof Error ? error.message : 'Kakao 로그인 인증에 실패했습니다.',
      })
      return false
    }
  },

  signOut: () => {
    tokenStore.clear()
    set({ status: 'signedOut', member: null, isNewUser: false, errorMessage: null })
  },

  clearError: () => set({ errorMessage: null }),

  demoteToGuest: () => {
    tokenStore.clear()
    tokenStore.isGuest = true
    set({ status: 'guest', member: null, isNewUser: false })
    void guestSession.ensure()
  },
}))

export function useIsGuest(): boolean {
  return useAuthStore((state) => state.status === 'guest')
}

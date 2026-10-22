import { create } from 'zustand'
import { useMorningCallStore } from './morningCallStore'
import { authApi } from '../api/authApi'
import { guestSession } from '../api/guestSession'
import { memberApi } from '../api/memberApi'
import { tokenStore } from '../api/tokenStore'
import { resetGuestGates } from '../domain/guestGates'
import { useConsentStore } from './consentStore'
import { useStageStore } from './stageStore'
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
  /** 키(`login.*`) 또는 서버 `Error.message` — 화면은 `displayText` 로 키만 번역한다. */
  errorMessage: string | null

  bootstrap: () => void
  continueAsGuest: () => Promise<void>
  loginWithGoogle: (idToken: string) => Promise<boolean>
  loginWithKakaoCode: (code: string, redirectUri: string) => Promise<boolean>
  loginWithId: (loginId: string, password: string) => Promise<boolean>
  signOut: () => void
  /** 회원 탈퇴. 서버 삭제가 성공해야만 로컬 정리·로그아웃한다(iOS AuthManager.deleteAccount). */
  deleteAccount: () => Promise<boolean>
  clearError: () => void
  /** 프로필 저장 성공. 게이트가 닫히도록 회원 정보를 갱신하고 신규 표시를 지운다(iOS applyProfile). */
  applyProfile: (nickname: string, birthDate: string | null, gender: string | null) => void
}

/** 주인이 바뀌면 관계 캐시를 비운다(iOS TokenStore.save 의 switched 분기). */
function applySession(session: AuthSession, asGuest = false): void {
  memberApi.resetPreferences()
  const switched = tokenStore.member?.id !== session.member.id
  tokenStore.save(session, asGuest)
  if (switched) { useStageStore.getState().clear(); useMorningCallStore.getState().reset() }
}

/** 로그인 성공 공통 — 게스트로 세어 둔 체험 분량을 지운다. 남겨 두면 계정을 만들고 들어와도 같은 벽이 선다. */
function memberState(session: AuthSession) {
  resetGuestGates()
  // 신규 가입이면 동의 전 상태를 기기에 남긴다. isNewUser 는 프로필 저장 뒤 지워지므로
  // 동의 조회가 실패했을 때 이것이 동의 화면을 지킨다.
  if (session.is_new_user) useConsentStore.getState().markPending(session.member.id)
  return {
    status: 'member' as const,
    member: session.member,
    isNewUser: session.is_new_user,
    isLoading: false,
  }
}

let sessionEndedSubscribed = false

export const useAuthStore = create<AuthState>((set, get) => ({
  status: 'booting',
  member: null,
  isNewUser: false,
  isLoading: false,
  errorMessage: null,

  bootstrap: () => {
    // 회원 세션이 리프레시까지 실패해 끝나면 로그인 화면으로 보낸다(게스트 강등 금지).
    if (!sessionEndedSubscribed) {
      sessionEndedSubscribed = true
      guestSession.onSessionEnded(() => {
        memberApi.resetPreferences()
        useStageStore.getState().clear()
        set({ status: 'signedOut', member: null, isNewUser: false })
      })
    }

    // 게스트 플래그를 먼저 본다. 게스트도 세션 토큰을 저장하므로 토큰 유무로
    // 먼저 가르면 게스트가 로그인 회원으로 오인된다(iOS AuthManager.bootstrap).
    if (tokenStore.isGuest) {
      set({ status: 'guest', member: null })
      // 이전 실행에서 게스트로 들어왔지만 토큰이 없는 경우 보충한다.
      void guestSession.ensure()
      return
    }
    const token = tokenStore.accessToken
    if (token) {
      resetGuestGates()
      set({
        status: 'member',
        member: tokenStore.member,
        isNewUser: tokenStore.isNewUser,
      })
      return
    }
    set({ status: 'signedOut', member: null })
  },

  continueAsGuest: async () => {
    memberApi.resetPreferences()
    set({ errorMessage: null, isLoading: true })
    const wasMember = tokenStore.member !== null && !tokenStore.isGuest
    tokenStore.isGuest = true
    if (wasMember) useStageStore.getState().clear()
    // 대화 목록·이력 API 는 토큰이 없으면 401 이라 게스트도 세션을 발급받는다.
    await guestSession.ensure()
    set({ status: 'guest', member: null, isNewUser: false, isLoading: false })
  },

  loginWithGoogle: async (idToken) => {
    set({ isLoading: true, errorMessage: null })
    try {
      const session = await authApi.exchangeGoogleIdToken(idToken)
      applySession(session)
      set(memberState(session))
      return true
    } catch (error) {
      set({
        isLoading: false,
        errorMessage: error instanceof Error ? error.message : 'login.googleFailed',
      })
      return false
    }
  },

  loginWithKakaoCode: async (code, redirectUri) => {
    set({ isLoading: true, errorMessage: null })
    try {
      const session = await authApi.exchangeKakaoCode(code, redirectUri)
      applySession(session)
      set(memberState(session))
      return true
    } catch (error) {
      set({
        isLoading: false,
        errorMessage: error instanceof Error ? error.message : 'login.kakaoFailed',
      })
      return false
    }
  },

  loginWithId: async (loginId, password) => {
    set({ isLoading: true, errorMessage: null })
    try {
      const session = await authApi.signInWithId(loginId, password)
      applySession(session)
      set(memberState(session))
      return true
    } catch {
      set({ isLoading: false, errorMessage: 'login.invalidCredentials' })
      return false
    }
  },

  signOut: () => {
    memberApi.resetPreferences()
    useMorningCallStore.getState().reset()
    tokenStore.clear()
    useStageStore.getState().clear()
    set({ status: 'signedOut', member: null, isNewUser: false, errorMessage: null })
  },

  deleteAccount: async () => {
    const memberId = get().member?.id ?? null
    try {
      // 순서가 중요하다 — 서버 삭제가 성공한 뒤에만 로컬을 지운다. 먼저 지우면
      // 실패했을 때 계정은 살아 있는데 앱에서는 나가 있는 어긋난 상태가 된다.
      await memberApi.deleteMe()
    } catch {
      return false
    }
    // 같은 기기에서 재가입하면 새로 동의받아야 한다.
    if (memberId !== null) useConsentStore.getState().clear(memberId)
    memberApi.resetPreferences()
    useMorningCallStore.getState().reset()
    tokenStore.clear()
    useStageStore.getState().clear()
    set({ status: 'signedOut', member: null, isNewUser: false, errorMessage: null })
    return true
  },

  clearError: () => set({ errorMessage: null }),

  applyProfile: (nickname, birthDate, gender) => {
    const member = get().member
    if (!member) return
    const updated: AuthMember = { ...member, nickname, birth_date: birthDate, gender }
    tokenStore.member = updated
    tokenStore.isNewUser = false
    set({ member: updated, isNewUser: false })
  },
}))

export function useIsGuest(): boolean {
  return useAuthStore((state) => state.status === 'guest')
}

/**
 * 닉네임 또는 생년월일이 없으면 프로필 입력을 완료해야 한다.
 * 소셜 제공자가 닉네임을 넘겨준 신규 계정과 생년월일이 없는 기존 계정도
 * 연령 확인을 건너뛰지 않도록 `isNewUser`만으로 판단하지 않는다.
 */
export function needsProfileSetup(state: Pick<AuthState, 'status' | 'isNewUser' | 'member'>): boolean {
  if (state.status !== 'member' || !state.member) return false
  return (state.member.nickname ?? '').trim().length === 0 || !state.member.birth_date
}

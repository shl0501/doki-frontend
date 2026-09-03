import type { AuthMember, AuthSession } from './types'

/**
 * iOS `TokenStore.swift` 대응. Keychain 자리를 localStorage 가 대신한다.
 *
 * 게스트도 실제 토큰을 저장한다 — 대화 목록·이력 API 가 인증 필수라서다.
 * 다만 `isGuest` 는 끄지 않는다. 끄면 로그인 사용자로 오인된다.
 */

const KEY_ACCESS_TOKEN = 'dokilabs.accessToken'
const KEY_REFRESH_TOKEN = 'dokilabs.refreshToken'
const KEY_MEMBER = 'dokilabs.member'
const KEY_IS_GUEST = 'dokilabs.isGuest'
const KEY_IS_NEW_USER = 'dokilabs.isNewUser'

/** 사파리 프라이빗 모드 등에서 localStorage 접근 자체가 던진다. 조용히 메모리로 떨어진다. */
const memoryFallback = new Map<string, string>()

function readRaw(key: string): string | null {
  try {
    return window.localStorage.getItem(key)
  } catch {
    return memoryFallback.get(key) ?? null
  }
}

function writeRaw(key: string, value: string | null): void {
  try {
    if (value === null) window.localStorage.removeItem(key)
    else window.localStorage.setItem(key, value)
  } catch {
    if (value === null) memoryFallback.delete(key)
    else memoryFallback.set(key, value)
  }
}

export const tokenStore = {
  get accessToken(): string | null {
    const value = readRaw(KEY_ACCESS_TOKEN)
    return value && value.length > 0 ? value : null
  },

  set accessToken(value: string | null) {
    writeRaw(KEY_ACCESS_TOKEN, value)
  },

  /** 액세스 토큰이 만료됐을 때 세션을 살릴 열쇠. 없으면 재로그인뿐이다. */
  get refreshToken(): string | null {
    const value = readRaw(KEY_REFRESH_TOKEN)
    return value && value.length > 0 ? value : null
  },

  set refreshToken(value: string | null) {
    writeRaw(KEY_REFRESH_TOKEN, value)
  },

  get member(): AuthMember | null {
    const raw = readRaw(KEY_MEMBER)
    if (!raw) return null
    try {
      return JSON.parse(raw) as AuthMember
    } catch {
      return null
    }
  },

  set member(value: AuthMember | null) {
    writeRaw(KEY_MEMBER, value ? JSON.stringify(value) : null)
  },

  get isGuest(): boolean {
    return readRaw(KEY_IS_GUEST) === '1'
  },

  set isGuest(value: boolean) {
    writeRaw(KEY_IS_GUEST, value ? '1' : null)
  },

  get isNewUser(): boolean {
    return readRaw(KEY_IS_NEW_USER) === '1'
  },

  set isNewUser(value: boolean) {
    writeRaw(KEY_IS_NEW_USER, value ? '1' : null)
  },

  save(session: AuthSession, asGuest = false): void {
    this.isGuest = asGuest
    this.accessToken = session.access_token
    // 리프레시 토큰은 회전식이라 응답에 있을 때만 갈아 끼운다(iOS TokenStore.save).
    if (session.refresh_token && session.refresh_token.length > 0) {
      this.refreshToken = session.refresh_token
    }
    this.member = session.member
    this.isNewUser = session.is_new_user
  },

  clear(): void {
    this.accessToken = null
    this.refreshToken = null
    this.member = null
    this.isNewUser = false
    this.isGuest = false
  },
}

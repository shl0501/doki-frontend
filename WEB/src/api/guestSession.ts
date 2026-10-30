import { API_BASE_URL } from '../config/env'
import { DEFAULT_TIMEOUT_MS } from '../config/constants'
import { tokenStore } from './tokenStore'
import type { AuthSession } from './types'

/**
 * 세션 발급·회전을 한 곳으로 모은다. iOS `GuestSession.swift`(actor) 대응.
 *
 * 화면 여러 곳이 동시에 요청하면 발급이 중복된다 — 진행 중인 Promise 를 공유해서
 * 실제 요청은 한 번만 나가게 한다. Swift actor 의 `issuing` 태스크와 같은 역할이다.
 * **회전에서는 이 공유가 정확성 문제다**: 리프레시 토큰은 회전식이라 같은 토큰으로
 * 두 번 부르면 두 번째가 거부되고 세션이 통째로 죽는다.
 *
 * 여기서 `client.ts` 를 쓰지 않는 이유: client 가 auth 를 위해 이걸 부르므로
 * 서로 부르면 순환이 된다. 발급·회전 요청 자체는 인증이 없어 fetch 한 줄이면 충분하다.
 */

let issuing: Promise<void> | null = null

type SessionEndedListener = () => void
const sessionEndedListeners = new Set<SessionEndedListener>()

async function postJson(path: string, body: unknown, timeoutMs: number): Promise<AuthSession | null> {
  const controller = new AbortController()
  const timer = window.setTimeout(() => controller.abort(), timeoutMs)
  try {
    const response = await fetch(`${API_BASE_URL}${path}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'X-Client-Platform': 'web' },
      body: JSON.stringify(body),
      signal: controller.signal,
    })
    if (!response.ok) return null
    return (await response.json()) as AuthSession
  } catch {
    return null
  } finally {
    window.clearTimeout(timer)
  }
}

/**
 * 탭끼리 회전을 줄 세우는 잠금 이름. 토큰은 localStorage 라 탭이 함께 쓰는데 `issuing` 은
 * 탭 하나 안에서만 보인다. 서버는 같은 토큰을 한 번만 회전하므로(두 번째는 401) 탭 둘이
 * 겹치면 진 탭이 세션을 지워 버린다.
 */
const ROTATE_LOCK = 'dokilabs.auth.rotate'

/** Web Locks 가 없는 브라우저는 탭 안 줄 세우기만으로 돈다. */
function withRotateLock<T>(task: () => Promise<T>): Promise<T> {
  const locks = typeof navigator !== 'undefined' ? navigator.locks : undefined
  return locks ? locks.request(ROTATE_LOCK, task) : task()
}

/** 리프레시 토큰으로 세션을 회전시킨다. 성공하면 true — 회원이든 게스트든 그대로 이어진다. */
async function rotateSession(): Promise<boolean> {
  const seen = tokenStore.refreshToken
  if (!seen) return false
  return withRotateLock(async () => {
    const refresh = tokenStore.refreshToken
    // 잠금을 기다리는 사이 다른 탭이 회전을 끝냈으면 그 세션을 그대로 쓴다.
    if (refresh !== seen) return refresh !== null
    const session = await postJson('/api/v1/auth/refresh', { refresh_token: refresh }, 15_000)
    if (!session) return false
    tokenStore.save(session, tokenStore.isGuest)
    return true
  })
}

async function issueGuest(): Promise<void> {
  const session = await postJson('/api/v1/auth/guest', {}, DEFAULT_TIMEOUT_MS)
  // 발급 실패는 치명적이지 않다 — 다음 요청이 다시 시도한다.
  if (session) tokenStore.save(session, true)
}

async function issue(force: boolean): Promise<void> {
  // 401 로 들어온 갱신 요청은 먼저 리프레시 토큰으로 세션을 살린다.
  //
  // **예전에는 여기서 무조건 새 게스트를 받아 저장했다.** 로그인한 회원의
  // 액세스 토큰이 만료(7일)돼 401 이 나면, 회원 세션이 통째로 게스트로
  // 바뀌었다 — 로그인이 며칠마다 풀리고 관계 단계·동의까지 초기화되던 원인.
  if (force && (await rotateSession())) return

  // 회원 세션은 게스트 발급으로 대체하지 않는다. 리프레시까지 실패했으면
  // 세션이 정말 끝난 것이므로 지워서 로그인 화면으로 보낸다.
  if (force && !tokenStore.isGuest && tokenStore.member !== null) {
    tokenStore.clear()
    for (const listener of sessionEndedListeners) listener()
    return
  }

  await issueGuest()
}

async function run(force: boolean): Promise<void> {
  if (!force && tokenStore.accessToken) return

  if (issuing) {
    await issuing
    return
  }

  const task = issue(force)
  issuing = task
  try {
    await task
  } finally {
    issuing = null
  }
}

export const guestSession = {
  /** 토큰이 없으면 발급한다. 이미 있으면 아무것도 하지 않는다. */
  ensure: () => run(false),
  /** 401 을 받은 뒤처럼 기존 토큰이 무효일 때 — 회전을 먼저, 안 되면 게스트 재발급. */
  refresh: () => run(true),
  /**
   * 진행 중인 발급·회전이 있으면 끝날 때까지 기다리고, 없으면 바로 끝난다.
   * `optional` 요청이 쓴다. 발급을 시작하지 않는다.
   */
  awaitInFlight: (): Promise<void> => issuing ?? Promise.resolve(),
  /**
   * 회원 세션이 리프레시까지 실패해 끝났을 때 알린다. api 층이 stores 를 import 할 수
   * 없으므로(의존 방향) 리스너로 뒤집는다. authStore 가 한 번 구독한다.
   */
  onSessionEnded(listener: SessionEndedListener): () => void {
    sessionEndedListeners.add(listener)
    return () => sessionEndedListeners.delete(listener)
  },
}

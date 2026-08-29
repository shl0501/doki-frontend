import { API_BASE_URL } from '../config/env'
import { DEFAULT_TIMEOUT_MS } from '../config/constants'
import { tokenStore } from './tokenStore'
import type { AuthSession } from './types'

/**
 * 게스트 세션 발급을 한 곳으로 모은다. iOS `GuestSession.swift`(actor) 대응.
 *
 * 화면 여러 곳이 동시에 요청하면 발급이 중복된다 — 진행 중인 Promise 를 공유해서
 * 실제 요청은 한 번만 나가게 한다. Swift actor 의 `issuing` 태스크와 같은 역할이다.
 *
 * 여기서 `client.ts` 를 쓰지 않는 이유: client 가 auth 를 위해 이걸 부르므로
 * 서로 부르면 순환이 된다. 발급 요청 자체는 인증이 없어 fetch 한 줄이면 충분하다.
 */

let issuing: Promise<void> | null = null

async function issue(): Promise<void> {
  const controller = new AbortController()
  const timer = window.setTimeout(() => controller.abort(), DEFAULT_TIMEOUT_MS)
  try {
    const response = await fetch(`${API_BASE_URL}/api/v1/auth/guest`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: '{}',
      signal: controller.signal,
    })
    if (!response.ok) return
    const session = (await response.json()) as AuthSession
    tokenStore.save(session, true)
  } catch {
    // 발급 실패는 치명적이지 않다 — 다음 요청이 다시 시도한다.
  } finally {
    window.clearTimeout(timer)
  }
}

async function run(force: boolean): Promise<void> {
  if (!force && tokenStore.accessToken) return

  if (issuing) {
    await issuing
    return
  }

  const task = issue()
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
  /** 401 을 받은 뒤처럼 기존 토큰이 무효일 때 강제로 다시 받는다. */
  refresh: () => run(true),
}

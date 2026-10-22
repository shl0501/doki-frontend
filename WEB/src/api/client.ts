import { API_BASE_URL } from '../config/env'
import { DEFAULT_TIMEOUT_MS } from '../config/constants'
import { guestSession } from './guestSession'
import { tokenStore } from './tokenStore'
import { getLocale, translate, type TranslationParams } from '../i18n/locale'
import { serverErrorMessage } from '../domain/serverErrorMessage'

/**
 * HTTP 파사드. 인증·타임아웃·에러 매핑·401 재시도를 여기 한 곳에 가둔다.
 *
 * iOS 는 같은 로직이 Services 파일 12개에 흩어져 있어서(ConversationAPI 만 401 재시도를
 * 갖고 나머지는 없다) 동작이 파일마다 조금씩 다르다. 웹은 하나로 모아 그 차이를 없앤다.
 *
 * 한국어 폴백 문구는 `ConversationAPI.serverMessage` / `networkMessage` 를 그대로 옮겼고, 화면 언어로 번역해 던진다.
 */

export type AuthMode = 'none' | 'optional' | 'required'

export interface RequestOptions {
  method?: 'GET' | 'POST' | 'DELETE' | 'PUT' | 'PATCH'
  body?: unknown
  query?: Record<string, string | number | undefined | null>
  /**
   * none     — 토큰을 붙이지 않는다(게스트 발급·공개 조회).
   * optional — 토큰이 있으면 붙인다. 발급은 시작하지 않고 진행 중인 발급만 기다린다. 401 재시도 없음.
   * required — 먼저 게스트 세션을 확보하고, 401 이면 재발급 후 **정확히 한 번** 재시도.
   */
  auth?: AuthMode
  timeoutMs?: number
  signal?: AbortSignal
  /** 계정 설정처럼 요청 소유자가 고정된 작업은 발급·회전 뒤에도 전송 직전에 확인한다. */
  assertSession?: () => void
  /** fetch 캐시 모드. 프로필처럼 항상 새로 받아야 하는 요청은 'no-store'. */
  cache?: RequestCache
  /** 추가 헤더(예: Cache-Control). */
  headers?: Record<string, string>
  /** 문서가 사라지는 중(pagehide)에도 요청을 끝까지 보낸다. 통화 이탈 알림 같은 것. */
  keepalive?: boolean
}

/** 화면에 그대로 띄울 수 있는 한국어 메시지를 들고 다니는 에러. */
export class ApiError extends Error {
  readonly status: number
  /** 서버 `detail.code`(예: GUEST_CALL_LIMIT_REACHED, CHAT_STREAM_NOT_AVAILABLE). 없으면 null. */
  readonly code: string | null
  /** 서버 `detail` 객체의 나머지 필드(예: limit). 문자열 detail 이면 비어 있다. */
  readonly payload: Record<string, unknown>

  constructor(message: string, status: number, code: string | null = null, payload: Record<string, unknown> = {}) {
    super(message)
    this.name = 'ApiError'
    this.status = status
    this.code = code
    this.payload = payload
  }
}

/** 호출부가 취소한 요청. 화면은 이걸 에러로 표시하지 않는다. */
export function isAbortError(error: unknown): boolean {
  return error instanceof DOMException && error.name === 'AbortError'
}

/** 지금 화면 언어로 번역한다. 훅 밖(API 계층)이라 저장된 언어를 직접 읽는다. */
function localized(key: string, params?: TranslationParams): string {
  return translate(getLocale(), key, params)
}

/**
 * FastAPI 의 `detail` 은 문자열이거나 검증 오류 배열이다.
 * 배열이면 msg 만 줄바꿈으로 이어 붙인다(AuthAPI.serverErrorMessage 와 같은 규칙).
 */
function extractDetail(payload: unknown): string | null {
  if (!payload || typeof payload !== 'object') return null
  const detail = (payload as { detail?: unknown }).detail
  if (typeof detail === 'string' && detail.length > 0) return detail
  if (Array.isArray(detail)) {
    const messages = detail
      .map((item) => (item && typeof item === 'object' ? (item as { msg?: unknown }).msg : null))
      .filter((msg): msg is string => typeof msg === 'string' && msg.length > 0)
    if (messages.length > 0) return messages.join('\n')
  }
  return null
}

/** ConversationAPI.networkMessage — 연결 자체가 안 됐을 때. */
function networkMessage(error: unknown): string {
  if (isAbortError(error)) return localized('error.timeout')
  return localized('error.network')
}

function buildUrl(path: string, query?: RequestOptions['query']): string {
  const base = `${API_BASE_URL}${path}`
  if (!query) return base
  const params = new URLSearchParams()
  for (const [key, value] of Object.entries(query)) {
    if (value === undefined || value === null || value === '') continue
    params.set(key, String(value))
  }
  const search = params.toString()
  return search ? `${base}?${search}` : base
}

/** 한 번의 왕복 결과. 본문은 호출부가 정한 방식(`consume`)으로 이미 읽힌 값이다. */
export interface RawResult<T> {
  status: number
  ok: boolean
  body: T
}

async function sendOnce<T>(
  url: string,
  options: RequestOptions,
  withAuth: boolean,
  consume: (response: Response) => Promise<T>,
): Promise<RawResult<T>> {
  options.assertSession?.()
  options.signal?.throwIfAborted()
  const controller = new AbortController()
  const timeoutMs = options.timeoutMs ?? DEFAULT_TIMEOUT_MS
  const timer = window.setTimeout(() => controller.abort(), timeoutMs)

  // 호출부 취소(언마운트 등)도 같은 컨트롤러로 접어 준다.
  const onOuterAbort = () => controller.abort()
  options.signal?.addEventListener('abort', onOuterAbort)

  const headers: Record<string, string> = { ...(options.headers ?? {}) }
  // 성인 콘텐츠는 웹에만 나간다(앱은 스토어 정책으로 차단). 서버는 이 표식이 있고
  // 인증 성인일 때만 ADULT 등급을 내려 준다 — 헤더가 없으면 기본이 차단이다.
  headers['X-Client-Platform'] = 'web'
  if (options.body !== undefined) headers['Content-Type'] = 'application/json'
  if (withAuth) {
    const token = tokenStore.accessToken
    if (token) headers.Authorization = `Bearer ${token}`
  }

  try {
    const response = await fetch(url, {
      method: options.method ?? 'GET',
      headers,
      body: options.body === undefined ? undefined : JSON.stringify(options.body),
      signal: controller.signal,
      cache: options.cache,
      keepalive: options.keepalive,
    })
    // 본문 수신도 같은 타이머 안에서 끝나야 한다 — Response 를 그대로 넘기면 타이머가 먼저 풀린다.
    return { status: response.status, ok: response.ok, body: await consume(response) }
  } finally {
    window.clearTimeout(timer)
    options.signal?.removeEventListener('abort', onOuterAbort)
  }
}

function parseError(text: string, status: number): ApiError {
  let detail: string | null = null
  let code: string | null = null
  let payload: Record<string, unknown> = {}
  try {
    const parsed = JSON.parse(text) as { detail?: unknown }
    detail = extractDetail(parsed)
    // FastAPI `detail` 이 객체면({code, message, limit …}) 코드와 나머지를 따로 든다
    // (iOS CallSessionAPI 의 GUEST_CALL_LIMIT_REACHED 분기가 이걸 본다).
    const raw = parsed?.detail
    if (raw && typeof raw === 'object' && !Array.isArray(raw)) {
      const object = raw as Record<string, unknown>
      if (typeof object.code === 'string') code = object.code
      if (typeof object.message === 'string' && object.message.length > 0) detail = object.message
      payload = object
    }
  } catch {
    detail = null
  }
  // 서버 문장은 한국어다 — 다른 언어 화면에서는 코드로 번역 문구를 고른다(domain/serverErrorMessage).
  return new ApiError(serverErrorMessage(getLocale(), status, code, detail, localized), status, code, payload)
}

/**
 * 인증 · 타임아웃 · 401 한 번 재시도까지의 공통 경로. 본문을 **어떻게 읽을지**만 호출부가 정한다
 * (`consume`) — 타임아웃 타이머가 본문 수신까지 덮어야 해서 `Response` 를 그대로 넘기지 않는다.
 * 성공/실패 판정과 오류 변환은 부르는 쪽 몫이다.
 */
export async function sendAuthenticated<T>(
  path: string,
  options: RequestOptions,
  consume: (response: Response) => Promise<T>,
): Promise<RawResult<T>> {
  const auth = options.auth ?? 'optional'
  if (auth === 'required') await guestSession.ensure()
  // optional 요청은 발급을 시작하지 않고 진행 중인 발급만 기다린다. 서버는 optional 엔드포인트에서
  // 만료된 토큰을 조용히 익명으로 낮춘다(401 이 오지 않아 토큰도 갱신되지 않는다). 회원별 데이터가
  // 필요한 화면은 required 요청(예: 단계 refresh)도 함께 해야 한다.
  else if (auth === 'optional') await guestSession.awaitInFlight()

  const url = buildUrl(path, options.query)

  let result: RawResult<T>
  try {
    result = await sendOnce(url, options, auth !== 'none', consume)
  } catch (error) {
    if (isAbortError(error) && options.signal?.aborted) throw error
    throw new ApiError(networkMessage(error), 0)
  }

  // 토큰이 만료됐거나 저장이 유실된 경우 — 회전(또는 게스트 재발급) 뒤 **한 번만** 다시 시도한다.
  if (result.status === 401 && auth === 'required') {
    await guestSession.refresh()
    // 회원 세션이 리프레시까지 실패해 끝났으면 토큰이 없다. 무의미한 재시도 대신 401 을 그대로
    // 돌려준다 — 호출부가 던지고 authStore 가 세션 종료를 받아 로그인 화면으로 보낸다.
    if (tokenStore.accessToken) {
      try {
        result = await sendOnce(url, options, true, consume)
      } catch (error) {
        if (isAbortError(error) && options.signal?.aborted) throw error
        throw new ApiError(networkMessage(error), 0)
      }
    }
  }

  return result
}

/**
 * 요청 한 건. 성공하면 파싱된 본문, 실패하면 `ApiError` 를 던진다.
 *
 * 본문이 비어 있는 204/200 도 있으므로(팔로우 토글 등) `T` 가 void 인 호출을 허용한다.
 */
export async function apiFetch<T>(path: string, options: RequestOptions = {}): Promise<T> {
  const result = await sendAuthenticated(path, options, (response) => response.text())

  if (!result.ok) throw parseError(result.body, result.status)
  if (result.body.length === 0) return undefined as T

  try {
    return JSON.parse(result.body) as T
  } catch {
    throw new ApiError(localized('error.invalidResponse'), result.status)
  }
}

/**
 * 바이트를 그대로 받는다(다시 듣기 wav). `<audio src>` 로는 Bearer 를 못 실어서 여기로 받고
 * objectURL 로 튼다. 실패 응답은 `apiFetch` 와 같은 규칙으로 코드까지 파싱한다.
 */
export async function apiFetchBlob(path: string, options: RequestOptions = {}): Promise<Blob> {
  const result = await sendAuthenticated<Blob | string>(path, options, (response) =>
    response.ok ? response.blob() : response.text(),
  )

  if (!result.ok) throw parseError(typeof result.body === 'string' ? result.body : '', result.status)
  return result.body as Blob
}

/**
 * 성패만 필요한 요청(좋아요·팔로우 토글). 던지지 않고 boolean 을 돌려준다.
 * 화면은 이 값을 보고 낙관적 UI 를 되돌린다.
 */
export async function apiToggle(path: string, method: 'POST' | 'DELETE'): Promise<boolean> {
  try {
    await apiFetch<void>(path, { method, auth: 'required' })
    return true
  } catch {
    return false
  }
}

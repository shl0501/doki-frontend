import { API_BASE_URL } from '../config/env'
import { DEFAULT_TIMEOUT_MS } from '../config/constants'
import { guestSession } from './guestSession'
import { tokenStore } from './tokenStore'

/**
 * HTTP 파사드. 인증·타임아웃·에러 매핑·401 재시도를 여기 한 곳에 가둔다.
 *
 * iOS 는 같은 로직이 Services 파일 12개에 흩어져 있어서(ConversationAPI 만 401 재시도를
 * 갖고 나머지는 없다) 동작이 파일마다 조금씩 다르다. 웹은 하나로 모아 그 차이를 없앤다.
 *
 * 한국어 폴백 문구는 `ConversationAPI.serverMessage` / `networkMessage` 를 그대로 옮겼다.
 */

export type AuthMode = 'none' | 'optional' | 'required'

export interface RequestOptions {
  method?: 'GET' | 'POST' | 'DELETE' | 'PUT' | 'PATCH'
  body?: unknown
  query?: Record<string, string | number | undefined | null>
  /**
   * none     — 토큰을 붙이지 않는다(게스트 발급·공개 조회).
   * optional — 있으면 붙이고 없으면 그냥 간다. 401 재시도 없음.
   * required — 먼저 게스트 세션을 확보하고, 401 이면 재발급 후 **정확히 한 번** 재시도.
   */
  auth?: AuthMode
  timeoutMs?: number
  signal?: AbortSignal
  /** fetch 캐시 모드. 프로필처럼 항상 새로 받아야 하는 요청은 'no-store'. */
  cache?: RequestCache
  /** 추가 헤더(예: Cache-Control). */
  headers?: Record<string, string>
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

/** ConversationAPI.serverMessage — 상태코드별 한국어 폴백. */
function fallbackMessage(status: number): string {
  switch (status) {
    case 401:
      return '로그인이 필요합니다.'
    case 404:
      return '캐릭터를 찾을 수 없습니다.'
    case 422:
      return '메시지 형식이 올바르지 않습니다.'
    case 502:
      return '캐릭터 응답 생성에 실패했습니다. 잠시 후 다시 시도해 주세요.'
    default:
      return '메시지 전송에 실패했습니다.'
  }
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
  if (isAbortError(error)) return '서버 응답이 지연되고 있습니다. 잠시 후 다시 시도해 주세요.'
  return '서버에 연결할 수 없습니다. 백엔드가 실행 중인지 확인해 주세요.'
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

interface RawResult {
  status: number
  ok: boolean
  text: string
}

async function sendOnce(
  url: string,
  options: RequestOptions,
  withAuth: boolean,
): Promise<RawResult> {
  const controller = new AbortController()
  const timeoutMs = options.timeoutMs ?? DEFAULT_TIMEOUT_MS
  const timer = window.setTimeout(() => controller.abort(), timeoutMs)

  // 호출부 취소(언마운트 등)도 같은 컨트롤러로 접어 준다.
  const onOuterAbort = () => controller.abort()
  options.signal?.addEventListener('abort', onOuterAbort)

  const headers: Record<string, string> = { ...(options.headers ?? {}) }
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
    })
    return { status: response.status, ok: response.ok, text: await response.text() }
  } finally {
    window.clearTimeout(timer)
    options.signal?.removeEventListener('abort', onOuterAbort)
  }
}

function parseError(result: RawResult): ApiError {
  let detail: string | null = null
  let code: string | null = null
  let payload: Record<string, unknown> = {}
  try {
    const parsed = JSON.parse(result.text) as { detail?: unknown }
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
  return new ApiError(detail ?? fallbackMessage(result.status), result.status, code, payload)
}

/**
 * 요청 한 건. 성공하면 파싱된 본문, 실패하면 `ApiError` 를 던진다.
 *
 * 본문이 비어 있는 204/200 도 있으므로(팔로우 토글 등) `T` 가 void 인 호출을 허용한다.
 */
export async function apiFetch<T>(path: string, options: RequestOptions = {}): Promise<T> {
  const auth = options.auth ?? 'optional'
  if (auth !== 'none') await guestSession.ensure()

  const url = buildUrl(path, options.query)

  let result: RawResult
  try {
    result = await sendOnce(url, options, auth !== 'none')
  } catch (error) {
    if (isAbortError(error) && options.signal?.aborted) throw error
    throw new ApiError(networkMessage(error), 0)
  }

  // 토큰이 만료됐거나 저장이 유실된 경우 — 회전(또는 게스트 재발급) 뒤 **한 번만** 다시 시도한다.
  if (result.status === 401 && auth === 'required') {
    await guestSession.refresh()
    // 회원 세션이 리프레시까지 실패해 끝났으면 토큰이 없다. 무의미한 재시도 대신 그대로 알린다 —
    // authStore 가 세션 종료를 받아 로그인 화면으로 보낸다.
    if (!tokenStore.accessToken) throw parseError(result)
    try {
      result = await sendOnce(url, options, true)
    } catch (error) {
      if (isAbortError(error) && options.signal?.aborted) throw error
      throw new ApiError(networkMessage(error), 0)
    }
  }

  if (!result.ok) throw parseError(result)
  if (result.text.length === 0) return undefined as T

  try {
    return JSON.parse(result.text) as T
  } catch {
    throw new ApiError('서버 응답을 처리할 수 없습니다.', result.status)
  }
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

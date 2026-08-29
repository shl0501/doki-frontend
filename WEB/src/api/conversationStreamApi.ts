import { API_BASE_URL } from '../config/env'
import { STREAM_CONNECT_TIMEOUT_MS } from '../config/constants'
import { guestSession } from './guestSession'
import { tokenStore } from './tokenStore'

/**
 * 대화 SSE 스트리밍 — iOS `ConversationStreamAPI.swift` 포팅.
 *
 * 답변이 다 만들어질 때까지 기다리지 않고, 문장이 확정될 때마다 받아서 말풍선을 하나씩
 * 붙인다. 기존 `conversationApi.sendMessage` 는 그대로 남는다 — 이 엔드포인트는 chat-svc
 * 에 콘텐츠가 저작된 캐릭터에만 열리고(그 외에는 409), 서버 설정으로 꺼 둘 수도 있어서
 * (404), 두 경로 모두 살아 있어야 한다.
 *
 * `EventSource` 를 못 쓴다 — 그건 GET 전용인데 발화는 POST 다. `fetch` 의
 * `response.body.getReader()` 로 바이트를 직접 읽어 SSE 프레임을 만든다.
 */

/** 서버가 흘려보내는 한 조각. */
export type StreamEvent =
  /** 아직 확정되지 않은 초안. 화면에만 흐르고 저장되지 않는다. */
  | { type: 'draft_delta'; text: string }
  /** 초안이 무효가 됐다. 지금까지 그린 초안을 지운다. */
  | { type: 'draft_reset' }
  /** 문장 하나가 확정됐다. **TTS 는 여기서 쏜다.** */
  | { type: 'sentence'; text: string }
  /** 이 턴이 끝났다. 세그먼트 전체가 들어 있다(재접속 시 이것만 올 수 있다). */
  | { type: 'output_ready'; segments: string[] }
  /** 생성 실패. */
  | { type: 'failed'; code: string | null }

export class StreamError extends Error {
  readonly status: number
  readonly code: string | null

  constructor(status: number, code: string | null = null) {
    super(code ?? '대화 서버에 연결하지 못했습니다.')
    this.name = 'StreamError'
    this.status = status
    this.code = code
  }

  /** 기존(비스트리밍) 방식으로 되돌아가도 되는 실패인가. */
  get shouldFallBack(): boolean {
    return this.status === 404 || this.status === 409
  }
}

interface StreamOptions {
  /** 재시도해도 같은 값을 써야 한다 — 서버가 이 값으로 같은 턴을 알아보고 중복 생성을 막는다. */
  clientMessageId?: string
  ttsClientId?: string | null
  signal?: AbortSignal
}

/**
 * 한 턴을 보내고 서버가 흘려보내는 조각을 순서대로 받는다.
 *
 * 프레임 파싱 주의: **줄 단위 반복을 쓸 수 없다.** SSE 에서 빈 줄이 곧 프레임 경계인데
 * 줄 이터레이터는 빈 줄을 걸러 버린다. 그래서 바이트를 직접 모아 `\n\n`(0x0A 0x0A)에서
 * 끊는다. 경계까지 모인 뒤에 디코딩하므로 한글이 청크 경계에서 잘려도 깨지지 않는다.
 */
export async function* streamConversation(
  characterRef: string,
  message: string,
  options: StreamOptions = {},
): AsyncGenerator<StreamEvent, void, void> {
  await guestSession.ensure()

  const controller = new AbortController()
  const onOuterAbort = () => controller.abort()
  options.signal?.addEventListener('abort', onOuterAbort)
  // 스트림은 오래 열려 있다. 타임아웃은 연결(헤더 수신)까지만 걸린다.
  const connectTimer = window.setTimeout(() => controller.abort(), STREAM_CONNECT_TIMEOUT_MS)

  const headers: Record<string, string> = {
    'Content-Type': 'application/json',
    Accept: 'text/event-stream',
  }
  const token = tokenStore.accessToken
  if (token) headers.Authorization = `Bearer ${token}`

  const body: Record<string, unknown> = {
    message,
    client_message_id: options.clientMessageId ?? crypto.randomUUID(),
  }
  if (options.ttsClientId) body.tts_client_id = options.ttsClientId

  let response: Response
  try {
    response = await fetch(
      `${API_BASE_URL}/api/v1/conversations/${characterRef}/messages:stream`,
      { method: 'POST', headers, body: JSON.stringify(body), signal: controller.signal },
    )
  } finally {
    window.clearTimeout(connectTimer)
  }

  try {
    if (response.status !== 200) throw new StreamError(response.status)
    const reader = response.body?.getReader()
    if (!reader) throw new StreamError(-1)

    try {
      let buffer = new Uint8Array(0)
      for (;;) {
        const { done, value } = await reader.read()
        if (done) break
        const merged = new Uint8Array(buffer.length + value.length)
        merged.set(buffer)
        merged.set(value, buffer.length)
        buffer = merged

        for (;;) {
          const boundary = findFrameBoundary(buffer)
          if (boundary < 0) break
          const frame = buffer.slice(0, boundary)
          buffer = buffer.slice(boundary + 2)
          const event = parseFrame(new TextDecoder().decode(frame))
          if (event) yield event
        }
      }
      // 마지막 프레임이 빈 줄 없이 끝났으면 버린다. SSE 는 빈 줄에서만 프레임이
      // 확정된다 — 잘린 조각을 그리면 반쪽 문장이 남는다.
    } finally {
      reader.cancel().catch(() => {})
    }
  } finally {
    options.signal?.removeEventListener('abort', onOuterAbort)
  }
}

function findFrameBoundary(buffer: Uint8Array): number {
  for (let i = 0; i + 1 < buffer.length; i += 1) {
    if (buffer[i] === 0x0a && buffer[i + 1] === 0x0a) return i
  }
  return -1
}

function parseFrame(text: string): StreamEvent | null {
  let name: string | null = null
  const dataLines: string[] = []
  for (const line of text.split('\n')) {
    if (line.startsWith(':')) continue // 킵얼라이브 주석
    const colon = line.indexOf(':')
    if (colon < 0) continue
    const field = line.slice(0, colon)
    let value = line.slice(colon + 1)
    if (value.startsWith(' ')) value = value.slice(1)
    if (field === 'event') name = value
    else if (field === 'data') dataLines.push(value)
    // id 는 재접속용이라 이 화면에서는 안 쓴다
  }
  if (!name) return null

  const payload = parseJson(dataLines.join('\n'))
  switch (name) {
    case 'draft_delta': {
      const delta = typeof payload?.text === 'string' ? payload.text : ''
      return delta ? { type: 'draft_delta', text: delta } : null
    }
    case 'draft_reset':
      return { type: 'draft_reset' }
    case 'sentence': {
      const sentence = typeof payload?.text === 'string' ? payload.text : ''
      return sentence ? { type: 'sentence', text: sentence } : null
    }
    case 'output_ready': {
      const raw = Array.isArray(payload?.segments) ? payload.segments : []
      const segments = raw
        .map((item) =>
          item && typeof item === 'object' ? (item as { text?: unknown }).text : null,
        )
        .filter((t): t is string => typeof t === 'string' && t.length > 0)
      return { type: 'output_ready', segments }
    }
    case 'failed':
      return {
        type: 'failed',
        code: typeof payload?.errorCode === 'string' ? payload.errorCode : null,
      }
    default:
      // audio·video·accepted 는 이 화면이 쓰지 않는다.
      return null
  }
}

function parseJson(text: string): Record<string, unknown> | null {
  try {
    const value = JSON.parse(text)
    return value && typeof value === 'object' ? (value as Record<string, unknown>) : null
  } catch {
    return null
  }
}

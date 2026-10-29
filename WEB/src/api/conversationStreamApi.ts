import { API_BASE_URL } from '../config/env'
import { STREAM_CONNECT_TIMEOUT_MS } from '../config/constants'
import type { ConversationStreamEnvelope, ConversationStreamEvent } from '../domain/conversationTurnState'
import { isFinalTurnRefusal } from '../domain/webDailyLimit'
import { guestSession } from './guestSession'
import { tokenStore } from './tokenStore'

/**
 * 대화 SSE 전송 계층 — iOS `ConversationStreamAPI.swift`(LiveConversationStreamTransport) 포팅.
 *
 * 두 경로 `messages:stream`(유저 발화)과 `opening:stream`(캐릭터가 먼저 여는 첫 마디)은 같은 SSE
 * 프레임을 흘려보내므로 아래 계층은 전부 공유한다. 재수신은 `GET …/turns/{id}/events` +
 * `Last-Event-ID` 로 한다. 상태머신(검증·재시도)은 `api/conversationTurnStream.ts` 와
 * `domain/conversationTurnState.ts` 에 있다 — 여기는 바이트를 봉투로 바꾸는 일만 한다.
 *
 * `EventSource` 를 못 쓴다 — 그건 GET 전용인데 발화는 POST 다. `fetch` 의
 * `response.body.getReader()` 로 바이트를 직접 읽어 SSE 프레임을 만든다.
 *
 * 프레임 파싱 주의: **줄 단위 반복을 쓸 수 없다.** SSE 에서 빈 줄이 곧 프레임 경계인데
 * 줄 이터레이터는 빈 줄을 걸러 버린다. 그래서 바이트를 직접 모아 `\n\n`(0x0A 0x0A)에서
 * 끊는다. 경계까지 모인 뒤에 디코딩하므로 한글이 청크 경계에서 잘려도 깨지지 않는다.
 */

export class StreamError extends Error {
  readonly status: number
  readonly code: string | null
  /** 서버 `detail` 객체의 나머지 필드(예: 하루 한도의 limit·used). 없으면 비어 있다. */
  readonly payload: Record<string, unknown>

  constructor(status: number, code: string | null = null, payload: Record<string, unknown> = {}) {
    super(code ?? 'error.chatServerUnavailable')
    this.name = 'StreamError'
    this.status = status
    this.code = code
    this.payload = payload
  }

  /**
   * 다시 보내도 같은 답이 올 거절인가 — 하루 대화 한도(429 DAILY_REPLY_LIMIT_REACHED)와
   * 웹 텍스트 채팅 막힘(403 TEXT_CHAT_DISABLED). 러너는 재시도하지 않고, 화면은 폴백하지 않는다.
   */
  get isFinalRefusal(): boolean {
    return isFinalTurnRefusal(this.code)
  }

  /**
   * 이 방에서는 영영 안 되는 실패인가 — 다시 보내도 같아서 러너가 재시도하지 않는다.
   * 409 는 두 갈래라 상태 코드만으로 못 가른다: `ASSESSMENT_BACKLOG` 는 "지금은 말고"라
   * 재시도해야 하고, `CHAT_STREAM_NOT_AVAILABLE`·`OPENING_NOT_AVAILABLE` 만 여기에 든다.
   */
  get isUnavailableHere(): boolean {
    if (this.isFinalRefusal) return false
    return (
      this.status === 404 ||
      this.code === 'CHAT_STREAM_NOT_AVAILABLE' ||
      this.code === 'OPENING_NOT_AVAILABLE'
    )
  }

  /** 잠시 뒤 다시 POST 해 볼 만한 실패인가(iOS shouldRetryStream). */
  get shouldRetryStream(): boolean {
    if (this.isFinalRefusal) return false
    if (
      this.code === 'GENERATION_IN_PROGRESS' ||
      this.code === 'ASSESSMENT_BACKLOG' ||
      this.code === 'GENERATION_CAPACITY_EXCEEDED' ||
      this.code === 'CHAT_STREAM_CAPACITY_EXCEEDED'
    ) {
      return true
    }
    return this.status >= 500 && this.status < 600
  }
}

export class ProtocolViolationError extends StreamError {
  constructor(where: string) {
    super(200, `PROTOCOL_VIOLATION:${where}`)
    this.name = 'ProtocolViolationError'
  }
}

export interface ConversationTurnRequest {
  /** message = 유저 발화 / opening = 캐릭터가 먼저 여는 turn 0 (message 없음). */
  kind: 'message' | 'opening'
  characterRef: string
  message?: string | null
  /** 재시도해도 같은 값을 써야 한다 — 서버가 이 값으로 같은 턴을 알아보고 중복 생성을 막는다. */
  clientMessageId?: string | null
  ttsClientId?: string | null
  signal?: AbortSignal
}

export interface ConversationStreamConnection {
  /** 서버가 `x-chat-turn-id` 로 준 턴 ID. 재수신에 쓴다. 없으면 null. */
  turnId: string | null
  events: AsyncGenerator<ConversationStreamEnvelope, void, void>
}

/** POST messages:stream / opening:stream */
export async function postTurn(request: ConversationTurnRequest): Promise<ConversationStreamConnection> {
  await guestSession.ensure()
  const path =
    request.kind === 'opening'
      ? `/api/v1/conversations/${request.characterRef}/opening:stream`
      : `/api/v1/conversations/${request.characterRef}/messages:stream`
  const body: Record<string, unknown> = {}
  if (request.message != null) body.message = request.message
  if (request.clientMessageId) body.client_message_id = request.clientMessageId
  if (request.ttsClientId) body.tts_client_id = request.ttsClientId
  return open(path, { method: 'POST', body: JSON.stringify(body) }, request.signal)
}

/** GET …/turns/{id}/events — 끊긴 스트림을 `Last-Event-ID` 다음부터 이어받는다. */
export async function getTurnEvents(
  characterRef: string,
  turnId: string,
  afterEventId: number | null,
  signal?: AbortSignal,
): Promise<ConversationStreamConnection> {
  await guestSession.ensure()
  const headers: Record<string, string> = {}
  if (afterEventId !== null) headers['Last-Event-ID'] = String(afterEventId)
  return open(`/api/v1/conversations/${characterRef}/turns/${turnId}/events`, { method: 'GET', headers }, signal)
}

async function open(
  path: string,
  init: { method: 'GET' | 'POST'; body?: string; headers?: Record<string, string> },
  outerSignal?: AbortSignal,
): Promise<ConversationStreamConnection> {
  const controller = new AbortController()
  const onOuterAbort = () => controller.abort()
  outerSignal?.addEventListener('abort', onOuterAbort)
  // 스트림은 오래 열려 있다. 타임아웃은 연결(헤더 수신)까지만 걸린다.
  const connectTimer = window.setTimeout(() => controller.abort(), STREAM_CONNECT_TIMEOUT_MS)

  const headers: Record<string, string> = { Accept: 'text/event-stream', 'X-Client-Platform': 'web', ...(init.headers ?? {}) }
  if (init.body !== undefined) headers['Content-Type'] = 'application/json'
  const token = tokenStore.accessToken
  if (token) headers.Authorization = `Bearer ${token}`

  let response: Response
  try {
    response = await fetch(`${API_BASE_URL}${path}`, {
      method: init.method,
      headers,
      body: init.body,
      signal: controller.signal,
    })
  } catch (error) {
    outerSignal?.removeEventListener('abort', onOuterAbort)
    throw error
  } finally {
    window.clearTimeout(connectTimer)
  }

  if (response.status !== 200) {
    outerSignal?.removeEventListener('abort', onOuterAbort)
    // 오류 몸통은 스트림이 아니라 JSON 한 덩이로 온다. `detail.error.code` 또는 `detail.code`.
    const { code, payload } = await errorDetail(response)
    throw new StreamError(response.status, code, payload)
  }
  const reader = response.body?.getReader()
  if (!reader) {
    outerSignal?.removeEventListener('abort', onOuterAbort)
    throw new StreamError(-1)
  }

  const turnId = response.headers.get('x-chat-turn-id')
  const events = readEnvelopes(reader, () => outerSignal?.removeEventListener('abort', onOuterAbort))
  return { turnId: turnId && turnId.length > 0 ? turnId : null, events }
}

async function* readEnvelopes(
  reader: ReadableStreamDefaultReader<Uint8Array>,
  onFinish: () => void,
): AsyncGenerator<ConversationStreamEnvelope, void, void> {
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
        const envelope = parseFrame(new TextDecoder().decode(frame))
        if (envelope) yield envelope
      }
    }
    // 마지막 프레임이 빈 줄 없이 끝났으면 버린다. SSE 는 빈 줄에서만 프레임이 확정된다.
  } finally {
    reader.cancel().catch(() => {})
    onFinish()
  }
}

function findFrameBoundary(buffer: Uint8Array): number {
  for (let i = 0; i + 1 < buffer.length; i += 1) {
    if (buffer[i] === 0x0a && buffer[i + 1] === 0x0a) return i
  }
  return -1
}

/**
 * 프레임 → 봉투. 필드가 비었거나 형식이 틀리면 `ProtocolViolationError` 를 던진다(iOS `envelope(from:)`).
 * 모르는 이벤트(audio·video 등)는 `ignored` 로 흘려 커서만 전진시킨다.
 */
function parseFrame(text: string): ConversationStreamEnvelope | null {
  let name: string | null = null
  let id: number | null = null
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
    else if (field === 'id') {
      const parsed = Number.parseInt(value, 10)
      id = Number.isFinite(parsed) ? parsed : null
    }
  }
  if (!name) return id === null ? null : { id, event: { type: 'ignored' } }

  const payload = parseJson(dataLines.join('\n')) ?? {}
  const str = (key: string): string => (typeof payload[key] === 'string' ? (payload[key] as string) : '')
  const int = (key: string, fallback: number): number =>
    typeof payload[key] === 'number' && Number.isFinite(payload[key]) ? (payload[key] as number) : fallback
  const requireId = (): number => {
    if (id === null || id < 0) throw new ProtocolViolationError(name as string)
    return id
  }
  const require = (values: string[], attempt = 1, seq = 0) => {
    if (values.some((v) => v.length === 0) || attempt < 1 || seq < 0) throw new ProtocolViolationError('payload')
  }

  let event: ConversationStreamEvent
  switch (name) {
    case 'accepted': {
      const accepted = {
        generationJobId: str('generationJobId'),
        attempt: int('attempt', 0),
        executionMode: str('executionMode'),
      }
      return { id: requireId(), event: { type: 'accepted', accepted } }
    }
    case 'draft_delta': {
      const delta = {
        generationJobId: str('generationJobId'),
        attempt: int('attempt', 0),
        draftId: str('draftId'),
        seq: int('seq', -1),
        text: str('text'),
      }
      require([delta.generationJobId, delta.draftId, delta.text], delta.attempt, delta.seq)
      event = { type: 'draft_delta', delta }
      break
    }
    case 'draft_reset': {
      const reset = {
        attempt: int('attempt', 0),
        discardedDraftId: str('discardedDraftId'),
        reasonCode: str('reasonCode') || null,
      }
      require([reset.discardedDraftId, reset.reasonCode ?? ''], reset.attempt)
      event = { type: 'draft_reset', reset }
      break
    }
    case 'sentence': {
      const sentence = { generationJobId: str('generationJobId'), attempt: int('attempt', 0), text: str('text') }
      require([sentence.generationJobId, sentence.text], sentence.attempt)
      return { id: requireId(), event: { type: 'sentence', sentence } }
    }
    case 'output_ready': {
      const raw = Array.isArray(payload.segments) ? (payload.segments as unknown[]) : []
      const segments = raw.map((item) => {
        const object = item && typeof item === 'object' ? (item as Record<string, unknown>) : {}
        return {
          segmentId: typeof object.segmentId === 'string' ? object.segmentId : null,
          text: typeof object.text === 'string' ? object.text : '',
        }
      })
      const ready = {
        generationJobId: str('generationJobId'),
        attempt: int('attempt', 0),
        turnNo: typeof payload.turnNo === 'number' ? (payload.turnNo as number) : null,
        segments,
        // 소리는 어느 턴이든 프레임에 없다 — 회선(gateway)으로 온다. 저작 첫 마디도 같다(2026-09-17):
        // 서버가 발행해 둔 소리를 회선으로 흘리므로 옛 `audioUrl` 은 더 오지 않고, 와도 읽지 않는다.
      }
      require([ready.generationJobId], ready.attempt)
      if (segments.some((s) => !s.segmentId || s.text.length === 0)) throw new ProtocolViolationError(name)
      return { id: requireId(), event: { type: 'output_ready', ready } }
    }
    case 'assessment_ready': {
      const affinityObject = payload.affinity && typeof payload.affinity === 'object'
        ? (payload.affinity as Record<string, unknown>)
        : null
      const lastObject = affinityObject?.lastTurn && typeof affinityObject.lastTurn === 'object'
        ? (affinityObject.lastTurn as Record<string, unknown>)
        : null
      const score = affinityObject?.score
      const target = affinityObject?.target
      const turnNo = payload.turnNo
      if (
        !affinityObject ||
        typeof score !== 'number' || !Number.isInteger(score) || score < 0 || score > 100 ||
        typeof target !== 'number' || !Number.isInteger(target) || target < 1 || target > 100 ||
        typeof turnNo !== 'number' || !Number.isInteger(turnNo) || turnNo < 0
      ) {
        throw new ProtocolViolationError(name)
      }
      const lastTurn = lastObject === null
        ? null
        : {
            turnNo: typeof lastObject.turnNo === 'number' && Number.isInteger(lastObject.turnNo) ? lastObject.turnNo : -1,
            turnTotal: typeof lastObject.turnTotal === 'number' && Number.isInteger(lastObject.turnTotal) ? lastObject.turnTotal : 0,
            topCategory: typeof lastObject.topCategory === 'string' ? lastObject.topCategory : null,
          }
      if (lastTurn && lastTurn.turnNo < 0) throw new ProtocolViolationError(name)
      const assessment = {
        generationJobId: str('generationJobId'),
        attempt: int('attempt', 0),
        turnNo,
        affinity: {
          score,
          target,
          rulesVersion: typeof affinityObject.rulesVersion === 'string' ? affinityObject.rulesVersion : null,
          lastTurn,
        },
      }
      require([assessment.generationJobId], assessment.attempt)
      return { id: requireId(), event: { type: 'assessment_ready', assessment } }
    }
    case 'failed': {
      const failure = { errorCode: str('errorCode') || null, retryable: payload.retryable === true }
      require([failure.errorCode ?? ''])
      return { id: requireId(), event: { type: 'failed', failure } }
    }
    default:
      event = { type: 'ignored' }
  }
  return { id, event }
}

function parseJson(text: string): Record<string, unknown> | null {
  try {
    const value = JSON.parse(text)
    return value && typeof value === 'object' ? (value as Record<string, unknown>) : null
  } catch {
    return null
  }
}

/**
 * 오류 몸통의 `detail.error.code` 또는 `detail.code`, 그리고 `detail` 의 나머지(limit·used 등).
 * 몸통이 없거나 길어도 상태 코드로만 분기한다.
 */
async function errorDetail(response: Response): Promise<{ code: string | null; payload: Record<string, unknown> }> {
  try {
    const text = (await response.text()).slice(0, 8192)
    const root = parseJson(text)
    const detail = root?.detail
    if (!detail || typeof detail !== 'object' || Array.isArray(detail)) return { code: null, payload: {} }
    const object = detail as Record<string, unknown>
    const error = object.error
    if (error && typeof error === 'object' && typeof (error as Record<string, unknown>).code === 'string') {
      return { code: (error as Record<string, unknown>).code as string, payload: object }
    }
    return { code: typeof object.code === 'string' ? object.code : null, payload: object }
  } catch {
    return { code: null, payload: {} }
  }
}

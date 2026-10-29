import { ConversationTurnState, type ConversationTurnEffect, type ConversationStreamEnvelope } from '../domain/conversationTurnState'
import {
  getTurnEvents,
  postTurn,
  ProtocolViolationError,
  StreamError,
  type ConversationStreamConnection,
  type ConversationTurnRequest,
} from './conversationStreamApi'

/**
 * 한 턴을 끝까지 받아 내는 러너 — iOS `ConversationTurnStream.run` 포팅.
 *
 * - POST 는 최대 4회. 지연 0.5/1/2s + 지터(0~0.25s), 상한 10s.
 * - 스트림이 도중에 끊기거나 프로토콜이 어긋나면, 서버가 `x-chat-turn-id` 를 줬을 때 2초 뒤
 *   `GET …/turns/{id}/events` 로 내구 커서 다음부터 이어받는다. 성공하면 거기서 끝.
 * - 폴백해야 하는 실패(404 / CHAT_STREAM_NOT_AVAILABLE / OPENING_NOT_AVAILABLE)는 그대로 던진다.
 * - 재시도로 풀리지 않는 거절(DAILY_REPLY_LIMIT_REACHED / TEXT_CHAT_DISABLED)도 그대로 던진다.
 * - 재시도가 소진되면 `STREAM_RETRY_EXHAUSTED`.
 *
 * 효과(`ConversationTurnEffect`)는 상태머신이 검증을 끝낸 것만 나간다 — 화면은 이걸 그대로 그린다.
 *
 * 성공하면 서버가 준 `x-chat-turn-id` 를 돌려준다(못 받았으면 null) — 다시 듣기가 그 턴의
 * 소리를 원장에서 찾는 열쇠다.
 */
export interface RunTurnOptions {
  maxPosts?: number
  sleep?: (ms: number) => Promise<void>
  jitter?: () => number
  /** output_ready 뒤의 assessment_ready까지 읽는다. 미션 통화에서만 켠다. */
  awaitAssessment?: boolean
}

export interface RunTurnResult {
  turnId: string | null
}

const defaultSleep = (ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms))

export async function runConversationTurn(
  request: ConversationTurnRequest,
  onEffect: (effect: ConversationTurnEffect) => void,
  options: RunTurnOptions = {},
): Promise<RunTurnResult> {
  const maxPosts = options.maxPosts ?? 4
  const sleep = options.sleep ?? defaultSleep
  const jitter = options.jitter ?? (() => Math.random() * 0.25)
  const awaitAssessment = options.awaitAssessment ?? false

  const state = new ConversationTurnState()
  let turnId: string | null = null
  let posts = 0

  while (posts < maxPosts) {
    throwIfAborted(request.signal)
    posts += 1
    try {
      const connection = await postTurn(request)
      if (connection.turnId) turnId = connection.turnId
      await consume(connection, state, onEffect, request.signal, awaitAssessment)
      if (turnComplete(state, awaitAssessment)) return { turnId }
      if (state.phase === 'failed' && !state.retryableFailure) throw new StreamError(200, 'FAILED')
    } catch (error) {
      if (isAbort(error, request.signal)) throw error
      if (error instanceof StreamError && error.isUnavailableHere) throw error
      // 하루 대화 한도·웹 텍스트 채팅 막힘 — 다시 보내도 같은 답이다. 재시도 없이 바로 넘긴다.
      if (error instanceof StreamError && error.isFinalRefusal) throw error
      // 이미 대화가 오간 run 이다(이어하기, api-svc 3ba5ad4). 다시 보내도 같은 409 라 바로 넘긴다 —
      // 부른 쪽이 서버 전사로 화면을 맞춘다.
      if (error instanceof StreamError && error.code === 'OPENING_ALREADY_PLAYED') throw error
      if (error instanceof StreamError && !error.shouldRetryStream && !(error instanceof ProtocolViolationError) && error.code === 'FAILED') {
        throw error
      }
      // output_ready까지 확정된 뒤 늦은 assessment만 복구하는 경우, 이미 화면에 붙인
      // 정본 자막을 지우면 안 된다. 생성 스트림 자체가 끊긴 경우에만 초안을 걷는다.
      if (state.phase !== 'succeeded') {
        onEffect({ type: 'clearDraft' })
        state.draftText = ''
        state.draftId = null
      }
      if (turnId) {
        const recovered = await recover(request, turnId, state, onEffect, sleep, awaitAssessment)
        if (recovered) return { turnId }
      }
    }
    if (turnComplete(state, awaitAssessment)) return { turnId }
    if (posts >= maxPosts) break
    const delay = Math.min(retryDelaySeconds(posts) + jitter(), 10)
    await sleep(delay * 1000)
    state.prepareNextAttempt()
  }
  throw new StreamError(503, 'STREAM_RETRY_EXHAUSTED')
}

async function consume(
  connection: ConversationStreamConnection,
  state: ConversationTurnState,
  onEffect: (effect: ConversationTurnEffect) => void,
  signal?: AbortSignal,
  awaitAssessment = false,
): Promise<void> {
  for await (const envelope of connection.events as AsyncGenerator<ConversationStreamEnvelope>) {
    throwIfAborted(signal)
    const effects = state.reduce(envelope)
    for (const effect of effects) onEffect(effect)
    if (state.phase === 'failed') return
    if (state.phase === 'succeeded' && (!awaitAssessment || state.assessmentReceived)) return
    if (state.needsRecovery) throw new ProtocolViolationError('stream')
  }
  if (
    (state.phase !== 'succeeded' && state.phase !== 'failed') ||
    (state.phase === 'succeeded' && awaitAssessment && !state.assessmentReceived)
  ) {
    throw new StreamError(200, 'UNEXPECTED_EOF')
  }
}

async function recover(
  request: ConversationTurnRequest,
  turnId: string,
  state: ConversationTurnState,
  onEffect: (effect: ConversationTurnEffect) => void,
  sleep: (ms: number) => Promise<void>,
  awaitAssessment: boolean,
): Promise<boolean> {
  await sleep(2000)
  try {
    const connection = await getTurnEvents(request.characterRef, turnId, state.durableCursor, request.signal)
    await consume(connection, state, onEffect, request.signal, awaitAssessment)
  } catch (error) {
    if (isAbort(error, request.signal)) throw error
    if (error instanceof StreamError && error.isUnavailableHere) throw error
    return false
  }
  return turnComplete(state, awaitAssessment)
}

/** output_ready만으로 끝내지 말고, 요청한 화면은 assessment_ready까지 받은 뒤 완료한다. */
function turnComplete(state: ConversationTurnState, awaitAssessment: boolean): boolean {
  return state.phase === 'succeeded' && (!awaitAssessment || state.assessmentReceived)
}

function retryDelaySeconds(postCount: number): number {
  switch (postCount) {
    case 1:
      return 0.5
    case 2:
      return 1.0
    default:
      return 2.0
  }
}

function throwIfAborted(signal?: AbortSignal): void {
  if (signal?.aborted) throw new DOMException('aborted', 'AbortError')
}

function isAbort(error: unknown, signal?: AbortSignal): boolean {
  return (error instanceof DOMException && error.name === 'AbortError') || signal?.aborted === true
}

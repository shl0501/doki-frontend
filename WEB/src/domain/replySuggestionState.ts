import type { ReplySuggestionItem, ReplySuggestionsResponse } from '../api/replySuggestionsApi'

/**
 * 추천 답변의 화면 상태와 조회 규칙 — 설계 §8 의 클라이언트 계약.
 *
 * 상태는 셋뿐이다. `hidden`(없음·실패·늦은 응답), `loading`(요청 진행), `ready`(버튼 3개).
 * 새 턴의 `beginReplySuggestions` 가 오면 이전 것은 즉시 무효고, 늦게 도착한 결과는 turnId 나
 * generation 이 달라 `applyReplySuggestionOutcome` 이 버린다 — 사용자가 전송을 누른 순간
 * 답변을 기다리지 않고 추천을 감추는 것도 같은 장치를 쓴다(호출부가 generation 을 올린다).
 *
 * 조회는 확정 직후 POST 한 번, 그리고 202·응답 유실·timeout·503 일 때만 같은 경로 GET 이다.
 * 첫 250ms, 이후 500ms 간격으로 물러나되 **최초 POST 부터 3초**를 넘기지 않고, 각 요청에는 그때
 * 남은 예산만 AbortController 로 준다. 응답의 `retryAfterMs` 보다 빠르게 조회하지 않는다.
 *
 * transport 는 인자로 받는다 — React·fetch 무의존이라 `node --test` 에서 가짜 타이머로
 * 예산·취소·늦은 응답을 그대로 재현할 수 있다.
 */

/** 최초 POST 부터의 전체 예산. 설계의 `client 대기 3초` 다. */
export const REPLY_SUGGESTION_BUDGET_MS = 3000
/** 202 를 받은 뒤 첫 확인까지. */
export const REPLY_SUGGESTION_FIRST_DELAY_MS = 250
/** 이후 확인 간격 — 서버가 주는 `retryAfterMs` 보다 빠르면 그쪽을 쓴다. */
export const REPLY_SUGGESTION_POLL_DELAY_MS = 500
/** 화면에 붙일 버튼 수. 서버 계약과 같다. */
export const REPLY_SUGGESTION_ITEM_LIMIT = 3

export type ReplySuggestionState =
  | { status: 'hidden' }
  | { status: 'loading'; turnId: string; generation: number }
  | {
      status: 'ready'
      turnId: string
      generation: number
      items: ReadonlyArray<ReplySuggestionItem>
    }

/** 조회 결과. `ready` 가 아니면 화면은 추천 영역을 감춘다(대화는 그대로 돈다). */
export type ReplySuggestionOutcome = { kind: 'ready'; items: ReplySuggestionItem[] } | { kind: 'hidden' }

/** 실패·늦은 응답·이탈이 만드는 단일 상태. 같은 객체를 돌려줘 React 가 불필요하게 다시 그리지 않는다. */
export const HIDDEN_REPLY_SUGGESTIONS: ReplySuggestionState = { status: 'hidden' }

/** 추천을 청한 턴 — 곧바로 `loading` 으로 그린다. 입력창은 이 상태와 무관하게 계속 쓸 수 있다. */
export function beginReplySuggestions(turnId: string, generation: number): ReplySuggestionState {
  return { status: 'loading', turnId, generation }
}

/** 전송·이탈·챕터 전환·통화 종료에서 부른다. 진행 중이던 조회는 호출부가 abort 한다. */
export function hideReplySuggestions(): ReplySuggestionState {
  return HIDDEN_REPLY_SUGGESTIONS
}

/**
 * 조회 결과를 상태에 얹는다. **turnId 나 generation 이 다르면 그대로 둔다** — 늦게 온 지난 턴의
 * 응답이나 이미 감춘 뒤 도착한 응답이 화면을 되살리지 못하게 하는 자리다.
 */
export function applyReplySuggestionOutcome(
  state: ReplySuggestionState,
  turnId: string,
  generation: number,
  outcome: ReplySuggestionOutcome,
): ReplySuggestionState {
  if (state.status === 'hidden') return state
  if (state.turnId !== turnId || state.generation !== generation) return state
  if (outcome.kind !== 'ready') return hideReplySuggestions()
  const items = outcome.items.slice(0, REPLY_SUGGESTION_ITEM_LIMIT)
  if (items.length === 0) return hideReplySuggestions()
  return { status: 'ready', turnId, generation, items }
}

/** 화면이 그릴 문구. `ready` 가 아니면 빈 배열이다. */
export function replySuggestionTexts(state: ReplySuggestionState): readonly string[] {
  return state.status === 'ready' ? state.items.map((item) => item.text) : []
}

export interface ReplySuggestionPollDeps {
  /** POST `{}`. 한 턴에 한 번만 부른다. */
  post: (signal: AbortSignal) => Promise<ReplySuggestionsResponse>
  /** 같은 경로 GET. 확인만 한다. */
  get: (signal: AbortSignal) => Promise<ReplySuggestionsResponse>
  /** 화면 이탈·새 턴 시작. 걸리면 `AbortError` 로 끊고 결과를 만들지 않는다. */
  signal?: AbortSignal
  expectedTurnId?: string
  /** 남은 예산을 재는 시계(테스트 주입용). */
  now?: () => number
  /** 폴링 간격 잠(테스트 주입용). */
  sleep?: (ms: number) => Promise<void>
  /** 전체 예산. 기본 3초. */
  budgetMs?: number
}

/** 남은 예산 안에서 요청 하나를 끊었다. 화면은 추천만 감춘다 — 오류로 띄우지 않는다. */
export class ReplySuggestionBudgetError extends Error {
  constructor() {
    super('reply suggestion budget exhausted')
    this.name = 'ReplySuggestionBudgetError'
  }
}

const defaultNow = () => Date.now()
const defaultSleep = (ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms))

/**
 * 확정 직후 한 번의 POST 와, 필요할 때만 이어지는 GET 확인. 최초 호출부터 3초를 넘기지 않는다.
 *
 * - POST 가 `generating`(202)을 주면 250ms, 이후 500ms 간격으로 GET 한다.
 * - POST 자체가 유실·timeout·503 이면 **POST 를 다시 보내지 않고** 남은 예산 안에서 GET 만 한다.
 * - GET `not_requested`·`unavailable`·`disabled`·`stale` 이면 곧바로 끝낸다(무한 재시도 없음).
 * - 401 은 빈 목록 성공으로 삼키지 않고 그대로 던져 기존 인증 흐름으로 보낸다.
 * - 404(구 배포에 라우트 없음)는 조회 없이 감춘다.
 */
export async function collectReplySuggestions(deps: ReplySuggestionPollDeps): Promise<ReplySuggestionOutcome> {
  const now = deps.now ?? defaultNow
  const sleep = deps.sleep ?? defaultSleep
  const outer = deps.signal
  const deadline = now() + (deps.budgetMs ?? REPLY_SUGGESTION_BUDGET_MS)

  const remaining = () => deadline - now()
  const aborted = () => outer?.aborted === true
  const abortNow = (): never => {
    throw new DOMException('aborted', 'AbortError')
  }

  /** 이 요청 하나에 남은 시간만 준다. 예산이 끊으면 `ReplySuggestionBudgetError`. */
  const guarded = async <T>(call: (signal: AbortSignal) => Promise<T>): Promise<T> => {
    const left = remaining()
    if (left <= 0) throw new ReplySuggestionBudgetError()
    const controller = new AbortController()
    const onOuterAbort = () => controller.abort()
    outer?.addEventListener('abort', onOuterAbort)
    let expired = false
    const timer = setTimeout(() => {
      expired = true
      controller.abort()
    }, left)
    try {
      const result = await call(controller.signal)
      if (aborted()) abortNow()
      if (remaining() <= 0) throw new ReplySuggestionBudgetError()
      return result
    } catch (error) {
      if (expired) throw new ReplySuggestionBudgetError()
      throw error
    } finally {
      clearTimeout(timer)
      outer?.removeEventListener('abort', onOuterAbort)
    }
  }

  if (aborted()) abortNow()

  let response: ReplySuggestionsResponse | null = null
  try {
    response = await guarded(deps.post)
  } catch (error) {
    if (aborted()) abortNow()
    if (isAuthFailure(error)) throw error
    if (statusOf(error) === 404) return { kind: 'hidden' }
    // 응답 유실·timeout·409·503 — 남은 예산 안에서 GET 으로만 확인한다. POST 는 한 번뿐이다.
    response = null
  }

  if (response !== null) {
    const settled = interpret(response, deps.expectedTurnId)
    if (settled !== null) return settled
  }

  let delay = Math.max(REPLY_SUGGESTION_FIRST_DELAY_MS, response?.retryAfterMs ?? 0)
  for (;;) {
    const left = remaining()
    // deadline 이후에는 조회하지도, 응답을 기다리지도 않는다.
    if (left <= 0) return { kind: 'hidden' }
    await sleep(Math.min(delay, left))
    if (aborted()) abortNow()
    if (remaining() <= 0) return { kind: 'hidden' }

    let answered: ReplySuggestionsResponse
    try {
      answered = await guarded(deps.get)
    } catch (error) {
      if (aborted()) abortNow()
      if (isAuthFailure(error)) throw error
      if (statusOf(error) === 404) return { kind: 'hidden' }
      // 확인 실패도 다음 간격으로 물러나 남은 예산 안에서 다시 본다.
      delay = Math.max(REPLY_SUGGESTION_POLL_DELAY_MS, delay)
      continue
    }

    const settled = interpret(answered, deps.expectedTurnId)
    if (settled !== null) return settled
    delay = Math.max(REPLY_SUGGESTION_POLL_DELAY_MS, answered.retryAfterMs ?? 0)
  }
}

/** 응답 하나를 결과로 옮긴다. 아직 `generating` 이면 null(계속 조회). */
function interpret(response: ReplySuggestionsResponse, expectedTurnId?: string): ReplySuggestionOutcome | null {
  if (expectedTurnId !== undefined && response.turnId !== expectedTurnId) return { kind: 'hidden' }
  if (response.status === 'generating') return null
  if (response.status !== 'ready') {
    // not_requested·disabled·unavailable·stale — 더 조회하지 않는다.
    return { kind: 'hidden' }
  }
  const items = response.suggestions
    .filter((item) => item.text.trim().length > 0)
    .slice(0, REPLY_SUGGESTION_ITEM_LIMIT)
  return items.length > 0 ? { kind: 'ready', items } : { kind: 'hidden' }
}

/** `client.ts` 의 `ApiError` 를 도메인이 직접 알 필요는 없다 — 401 만 구분하면 된다. */
function statusOf(error: unknown): number | null {
  if (!error || typeof error !== 'object') return null
  const status = (error as { status?: unknown }).status
  return typeof status === 'number' ? status : null
}

function isAuthFailure(error: unknown): boolean {
  return statusOf(error) === 401
}

/**
 * 추천 조회의 transport. turnId 는 턴마다 달라서 코디네이터가 닫아 준다 — 화면은
 * "이 턴의 추천" 이라고만 말하고, 경로에 무엇이 들어가는지는 모른다.
 */
export interface ReplySuggestionTransport {
  post: (turnId: string, signal: AbortSignal) => Promise<ReplySuggestionsResponse>
  get: (turnId: string, signal: AbortSignal) => Promise<ReplySuggestionsResponse>
}

export interface ReplySuggestionCoordinatorDeps extends ReplySuggestionTransport {
  /** 상태가 바뀔 때마다 부른다(React setState). 같은 객체면 부르지 않는다. */
  onChange: (state: ReplySuggestionState) => void
  now?: () => number
  sleep?: (ms: number) => Promise<void>
  budgetMs?: number
}

/**
 * 화면 하나가 들고 있는 추천 조회기 — 상태와 **세대**를 함께 관리한다.
 *
 * collectReplySuggestions 가 한 턴의 조회 규칙(3초 예산·폴링·POST 1회)을 맡는다면, 여기는
 * 그 조회를 **언제 시작하고 언제 버리는가**를 맡는다. 전송·이탈에서 hide() 를 부르면 진행 중
 * 조회가 곧바로 abort 되고 세대가 올라가므로, 그 조회가 뒤늦게 결과를 만들어도
 * applyReplySuggestionOutcome 이 같은 자리에서 버린다 — 사용자가 답변을 기다리지 않고
 * 감추라는 요구가 여기서 지켜진다.
 *
 * React·fetch 무의존이라 node --test 에서 가짜 타이머로 취소·늦은 응답을 그대로 재현한다.
 */
export class ReplySuggestionCoordinator {
  private generation = 0
  private lastTurnId: string | null = null
  private controller: AbortController | null = null
  private state: ReplySuggestionState = HIDDEN_REPLY_SUGGESTIONS
  private readonly deps: ReplySuggestionCoordinatorDeps

  constructor(deps: ReplySuggestionCoordinatorDeps) {
    this.deps = deps
  }

  /** 마지막으로 화면에 알린 상태. */
  get current(): ReplySuggestionState {
    return this.state
  }

  /** 확정된 턴 하나에 추천을 청한다. 이전 조회는 끊는다 — 한 화면에 한 턴만 본다. */
  begin(turnId: string): void {
    if (turnId === this.lastTurnId) return
    this.lastTurnId = turnId
    const generation = (this.generation += 1)
    this.controller?.abort()
    const controller = new AbortController()
    this.controller = controller
    this.publish(beginReplySuggestions(turnId, generation))
    void collectReplySuggestions({
      post: (signal) => this.deps.post(turnId, signal),
      get: (signal) => this.deps.get(turnId, signal),
      expectedTurnId: turnId,
      signal: controller.signal,
      now: this.deps.now,
      sleep: this.deps.sleep,
      budgetMs: this.deps.budgetMs,
    }).then(
      (outcome) => {
        // 지난 턴의 결과 — 지금 화면을 되살리지 못한다.
        if (generation !== this.generation) return
        if (this.controller === controller) this.controller = null
        this.publish(applyReplySuggestionOutcome(this.state, turnId, generation, outcome))
      },
      () => {
        // 401 은 client.ts 가 이미 인증 흐름을 돌린 뒤다 — 화면 오류로 띄우지 않고 추천만 감춘다.
        if (generation !== this.generation) return
        this.publish(hideReplySuggestions())
      },
    )
  }

  /** 전송·이탈·챕터 전환·통화 종료. 진행 중 조회를 끊고 즉시 감춘다. */
  hide(): void {
    this.generation += 1
    this.controller?.abort()
    this.controller = null
    this.publish(hideReplySuggestions())
  }

  /** 언마운트 — 조회만 끊고 상태는 알리지 않는다(사라지는 화면에 다시 그리기를 걸지 않는다). */
  dispose(): void {
    this.generation += 1
    this.controller?.abort()
    this.controller = null
  }

  private publish(state: ReplySuggestionState): void {
    if (state === this.state) return
    this.state = state
    this.deps.onChange(state)
  }
}

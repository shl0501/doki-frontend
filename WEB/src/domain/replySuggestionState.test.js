import assert from 'node:assert/strict'
import test from 'node:test'
import {
  applyReplySuggestionOutcome,
  beginReplySuggestions,
  collectReplySuggestions,
  hideReplySuggestions,
  HIDDEN_REPLY_SUGGESTIONS,
  ReplySuggestionCoordinator,
  replySuggestionTexts,
} from './replySuggestionState.ts'

/** 서버 응답 본문 하나. 테스트마다 필요한 필드만 덮어쓴다. */
function response(status, extra = {}) {
  return {
    status,
    turnId: 'turn-1',
    suggestions: [],
    suggestionSetId: null,
    reasonCode: null,
    retryAfterMs: null,
    basedOnTurnNo: 0,
    runId: 'run-1',
    ...extra,
  }
}

const ready = () =>
  response('ready', {
    suggestionSetId: 'set-1',
    suggestions: [
      { id: 'a', text: '첫 번째 추천' },
      { id: 'b', text: '두 번째 추천' },
      { id: 'c', text: '세 번째 추천' },
    ],
  })

const generating = (retryAfterMs = 250) => response('generating', { retryAfterMs })

/** HTTP 상태를 흉내낸 오류(`ApiError` 와 같은 모양). */
function httpError(status) {
  const error = new Error(`http ${status}`)
  error.status = status
  return error
}

/** 마이크로태스크를 다 흘려보낸다 — 가짜 타이머와 무관한 진짜 setImmediate. */
const flush = () => new Promise((resolve) => setImmediate(resolve))

/** 잠을 자는 `setTimeout` 은 가짜 타이머가 돌린다. 잔 간격을 기록해 스케줄을 검증한다. */
function recordingSleep(delays) {
  return (ms) => {
    delays.push(ms)
    return new Promise((resolve) => setTimeout(resolve, ms))
  }
}

/* ------------------------------ 상태 전이 ------------------------------ */

test('확정 턴을 시작하면 loading 이고 준비되면 문구 3개가 된다', () => {
  const loading = beginReplySuggestions('turn-1', 7)
  assert.deepEqual(loading, { status: 'loading', turnId: 'turn-1', generation: 7 })
  assert.deepEqual(replySuggestionTexts(loading), [])

  const outcome = { kind: 'ready', items: ready().suggestions }
  const next = applyReplySuggestionOutcome(loading, 'turn-1', 7, outcome)
  assert.equal(next.status, 'ready')
  assert.deepEqual(replySuggestionTexts(next), ['첫 번째 추천', '두 번째 추천', '세 번째 추천'])
})

test('세 개를 넘는 추천은 3개로 자른다', () => {
  const items = [1, 2, 3, 4].map((n) => ({ id: `i${n}`, text: `문구 ${n}` }))
  const next = applyReplySuggestionOutcome(beginReplySuggestions('turn-1', 1), 'turn-1', 1, {
    kind: 'ready',
    items,
  })
  assert.equal(next.status, 'ready')
  assert.equal(next.items.length, 3)
})

test('hidden 결과는 추천을 감추고, 늦은 결과는 되살리지 못한다', () => {
  const loading = beginReplySuggestions('turn-1', 3)
  const hidden = applyReplySuggestionOutcome(loading, 'turn-1', 3, { kind: 'hidden' })
  assert.equal(hidden.status, 'hidden')

  // 사용자가 전송을 눌러 감춘 뒤 도착한 결과(같은 세대) — 아무 일도 없어야 한다.
  const afterSend = hideReplySuggestions()
  assert.equal(applyReplySuggestionOutcome(afterSend, 'turn-1', 3, { kind: 'ready', items: ready().suggestions }).status, 'hidden')
  assert.equal(HIDDEN_REPLY_SUGGESTIONS.status, 'hidden')
})

test('다른 turnId·다른 세대의 늦은 응답은 폐기한다', () => {
  const loading = beginReplySuggestions('turn-2', 5)
  const items = ready().suggestions
  assert.equal(applyReplySuggestionOutcome(loading, 'turn-1', 5, { kind: 'ready', items }), loading)
  assert.equal(applyReplySuggestionOutcome(loading, 'turn-2', 4, { kind: 'ready', items }), loading)
  assert.equal(applyReplySuggestionOutcome(loading, 'turn-2', 4, { kind: 'hidden' }), loading)
})

/* ------------------------------ 조회 (POST 1회 + GET 확인) ------------------------------ */

test('202 를 받으면 250ms·500ms 간격으로 GET 하고 ready 에서 멈춘다', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'Date'] })
  const delays = []
  const calls = []
  let confirmations = 0
  const promise = collectReplySuggestions({
    post: async () => {
      calls.push('post')
      return generating()
    },
    get: async () => {
      calls.push('get')
      confirmations += 1
      return confirmations >= 2 ? ready() : generating(500)
    },
    sleep: recordingSleep(delays),
  })

  await flush()
  assert.deepEqual(calls, ['post'], 'POST 는 한 번뿐이다')

  t.mock.timers.tick(250)
  await flush()
  assert.deepEqual(calls, ['post', 'get'])

  t.mock.timers.tick(500)
  await flush()
  const outcome = await promise

  assert.equal(outcome.kind, 'ready')
  assert.deepEqual(calls, ['post', 'get', 'get'])
  assert.deepEqual(delays, [250, 500])
})

test('응답의 retryAfterMs 보다 빠르게 조회하지 않는다', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'Date'] })
  const delays = []
  let confirmations = 0
  const promise = collectReplySuggestions({
    post: async () => generating(),
    get: async () => {
      confirmations += 1
      return confirmations >= 2 ? ready() : generating(900)
    },
    sleep: recordingSleep(delays),
  })

  await flush()
  t.mock.timers.tick(250)
  await flush()
  t.mock.timers.tick(900)
  await flush()
  assert.equal((await promise).kind, 'ready')
  assert.deepEqual(delays, [250, 900])
})

test('POST 응답을 잃으면 다시 보내지 않고 GET 으로만 확인한다', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'Date'] })
  const calls = []
  const promise = collectReplySuggestions({
    post: async () => {
      calls.push('post')
      throw httpError(503)
    },
    get: async () => {
      calls.push('get')
      return calls.filter((call) => call === 'get').length >= 2 ? ready() : generating(500)
    },
    sleep: recordingSleep([]),
  })

  await flush()
  t.mock.timers.tick(250)
  await flush()
  t.mock.timers.tick(500)
  await flush()
  const outcome = await promise

  assert.equal(outcome.kind, 'ready')
  assert.equal(calls.filter((call) => call === 'post').length, 1, 'POST 는 새 identity 로 반복하지 않는다')
  assert.deepEqual(calls, ['post', 'get', 'get'])
})

test('GET not_requested·unavailable 이면 조회를 멈추고 감춘다', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'Date'] })
  let gets = 0
  const pending = collectReplySuggestions({
    post: async () => generating(),
    get: async () => {
      gets += 1
      return response('not_requested')
    },
    sleep: recordingSleep([]),
  })
  await flush()
  t.mock.timers.tick(250)
  await flush()
  assert.deepEqual(await pending, { kind: 'hidden' })
  assert.equal(gets, 1, 'not_requested 뒤에는 더 조회하지 않는다')

  const unavailable = collectReplySuggestions({
    post: async () => response('unavailable', { reasonCode: 'TIMEOUT' }),
    get: async () => {
      throw new Error('GET 을 부르면 안 된다')
    },
    sleep: recordingSleep([]),
  })
  await flush()
  assert.deepEqual(await unavailable, { kind: 'hidden' })

  const disabled = collectReplySuggestions({
    post: async () => response('disabled'),
    get: async () => {
      throw new Error('GET 을 부르면 안 된다')
    },
    sleep: recordingSleep([]),
  })
  await flush()
  assert.deepEqual(await disabled, { kind: 'hidden' })
})

test('각 요청에는 남은 3초 예산만 주고, 넘기면 감춘다', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'Date'] })
  const started = Date.now()
  let gets = 0
  const pending = collectReplySuggestions({
    post: async () => generating(),
    get: (signal) => {
      gets += 1
      // 서버가 영영 답하지 않는다 — 남은 예산이 끊어 줄 때만 풀린다.
      return new Promise((_, reject) => {
        signal.addEventListener('abort', () => reject(new DOMException('aborted', 'AbortError')))
      })
    },
    sleep: recordingSleep([]),
  })

  await flush()
  t.mock.timers.tick(250)
  await flush()
  assert.equal(gets, 1)

  t.mock.timers.tick(2750)
  await flush()
  assert.deepEqual(await pending, { kind: 'hidden' })
  assert.equal(Date.now() - started, 3000, '예산을 넘기지 않는다')
})

test('구 배포의 route 404 는 조회 없이 감춘다', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'Date'] })
  let gets = 0
  const outcome = await collectReplySuggestions({
    post: async () => {
      throw httpError(404)
    },
    get: async () => {
      gets += 1
      return ready()
    },
    sleep: recordingSleep([]),
  })
  assert.deepEqual(outcome, { kind: 'hidden' })
  assert.equal(gets, 0)
})

test('401 은 빈 목록 성공으로 삼키지 않고 그대로 던진다', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'Date'] })
  let gets = 0
  await assert.rejects(
    collectReplySuggestions({
      post: async () => {
        throw httpError(401)
      },
      get: async () => {
        gets += 1
        return ready()
      },
      sleep: recordingSleep([]),
    }),
    (error) => error.status === 401,
  )
  assert.equal(gets, 0)

  // GET 쪽에서 401 이 나도 같다 — 기존 인증 흐름으로 보낸다.
  const getDenied = collectReplySuggestions({
    post: async () => generating(),
    get: async () => {
      throw httpError(401)
    },
    sleep: recordingSleep([]),
  })
  // 거부를 타이머로 흘려보내기 전에 먼저 받아 둔다 — 미처리 거부로 새지 않게 한다.
  const denied = getDenied.then(
    () => null,
    (error) => error,
  )
  await flush()
  t.mock.timers.tick(250)
  await flush()
  assert.equal((await denied).status, 401)
})

test('전송·화면 이탈로 취소하면 AbortError 로 끊고 더 조회하지 않는다', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'Date'] })
  const controller = new AbortController()
  let posted = 0
  let gets = 0
  const pending = collectReplySuggestions({
    post: async () => {
      posted += 1
      return generating()
    },
    get: (signal) => {
      gets += 1
      return new Promise((_, reject) => {
        signal.addEventListener('abort', () => reject(new DOMException('aborted', 'AbortError')))
      })
    },
    signal: controller.signal,
    sleep: recordingSleep([]),
  })
  const settled = pending.then(
    () => 'resolved',
    (error) => error,
  )

  await flush()
  t.mock.timers.tick(250)
  await flush()
  assert.equal(gets, 1)

  controller.abort()
  await flush()
  const error = await settled
  assert.equal(error.name, 'AbortError')
  assert.equal(gets, 1, '취소 뒤에는 확인 요청을 더 보내지 않는다')
  assert.equal(posted, 1)
})

/* --------------------- 화면 조회기 (세대·취소·언마운트) --------------------- */

/** abort 를 무시하고 늦게 답하는 서버 — 망에서 흔한 "느린 성공" 을 재현한다. */
function slowPost(delayMs) {
  return () =>
    new Promise((resolve) => {
      setTimeout(() => resolve(ready()), delayMs)
    })
}

test('코디네이터는 확정 턴마다 한 번 청하고 상태 변화를 화면에 알린다', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'Date'] })
  const seen = []
  const posts = []
  const coordinator = new ReplySuggestionCoordinator({
    post: async (turnId) => {
      posts.push(turnId)
      return ready()
    },
    get: async () => {
      throw new Error('GET 을 부르면 안 된다')
    },
    onChange: (state) => seen.push(state.status),
    sleep: recordingSleep([]),
  })

  coordinator.begin('turn-1')
  assert.equal(coordinator.current.status, 'loading', '청한 즉시 로딩이다')
  await flush()

  assert.equal(coordinator.current.status, 'ready')
  assert.deepEqual(posts, ['turn-1'], 'POST 는 턴마다 한 번뿐이다')
  assert.deepEqual(seen, ['loading', 'ready'])
})

test('전송·이탈로 감추면 진행 중 조회를 끊고 늦은 성공도 버린다', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'Date'] })
  const seen = []
  const coordinator = new ReplySuggestionCoordinator({
    post: slowPost(50),
    get: async () => ready(),
    onChange: (state) => seen.push(state.status),
    sleep: recordingSleep([]),
  })

  coordinator.begin('turn-1')
  await flush()
  coordinator.hide()
  assert.equal(coordinator.current.status, 'hidden')

  // 이미 떠난 조회가 도착한다 — 세대가 달라 버튼을 되살리지 못한다.
  t.mock.timers.tick(50)
  await flush()
  assert.equal(coordinator.current.status, 'hidden')
  assert.deepEqual(seen, ['loading', 'hidden'], '지난 세대의 결과로는 다시 그리지 않는다')
})

test('언마운트(dispose)는 조회만 끊고 상태를 알리지 않는다', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'Date'] })
  const seen = []
  const coordinator = new ReplySuggestionCoordinator({
    post: slowPost(50),
    get: async () => ready(),
    onChange: (state) => seen.push(state.status),
    sleep: recordingSleep([]),
  })

  coordinator.begin('turn-1')
  coordinator.dispose()
  t.mock.timers.tick(50)
  await flush()

  assert.deepEqual(seen, ['loading'], '사라지는 화면에 다시 그리기를 걸지 않는다')
})

test('응답 본문의 turnId가 다르면 추천을 표시하지 않는다', async () => {
  const coordinator = new ReplySuggestionCoordinator({
    post: async () => ready(),
    get: async () => ready(),
    onChange: () => {},
  })
  coordinator.begin('turn-other')
  await flush()
  assert.equal(coordinator.current.status, 'hidden')
})

test('같은 확정 턴 알림이 반복되어도 POST는 한 번이다', async () => {
  let posts = 0
  const coordinator = new ReplySuggestionCoordinator({
    post: async () => { posts += 1; return ready() },
    get: async () => ready(),
    onChange: () => {},
  })
  coordinator.begin('turn-1')
  coordinator.begin('turn-1')
  await flush()
  assert.equal(posts, 1)
})

test('취소를 무시한 요청도 3초 뒤 도착한 ready는 버린다', async () => {
  let clock = 0
  const outcome = await collectReplySuggestions({
    post: async () => { clock = 3100; return ready() },
    get: async () => ready(),
    now: () => clock,
  })
  assert.equal(outcome.kind, 'hidden')
})

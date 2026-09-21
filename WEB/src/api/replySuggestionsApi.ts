import { apiFetch } from './client'

/**
 * 추천 답변 public API — api-svc 의
 * `POST|GET /api/v1/conversations/{character_ref}/turns/{turn_id}/reply-suggestions`.
 *
 * 캐릭터 응답이 확정(output_ready → commit)된 직후 POST `{}` 를 **한 턴에 한 번** 보내고, 202
 * (`generating`)이거나 응답을 잃었을 때만 같은 경로 GET 으로 확인한다. 언제·얼마나 폴링할지와
 * 남은 3초 예산을 요청마다 나눠 주는 일은 `domain/replySuggestionState.ts` 가 맡고, 여기는
 * 바이트를 응답 객체로 바꾸는 일만 한다.
 *
 * 구 배포에는 이 라우트가 없다(404) — 호출부는 추천 영역만 감춘다. 401 은 삼키지 않고 그대로
 * 던져 기존 인증 흐름(`client.ts` 의 게스트 확보·리프레시 1회 재시도)이 처리하게 한다.
 *
 * 서버 응답은 `turnId` 를 실어 보낸다(설계 §6). 다른 턴·다른 화면 세대의 늦은 응답을 버리는
 * 판단은 화면 상태가 하므로 여기서는 파싱만 한다.
 */

export type ReplySuggestionStatus =
  | 'ready'
  | 'generating'
  | 'not_requested'
  | 'disabled'
  | 'unavailable'
  | 'stale'

const KNOWN_STATUSES: ReadonlySet<string> = new Set<ReplySuggestionStatus>([
  'ready',
  'generating',
  'not_requested',
  'disabled',
  'unavailable',
  'stale',
])

/** 추천 한 줄. `id` 는 서버가 고정한 항목 UUID, `text` 는 입력창에 넣을 문구다. */
export interface ReplySuggestionItem {
  id: string
  text: string
}

export interface ReplySuggestionsResponse {
  status: ReplySuggestionStatus
  /** 이 추천이 기준으로 삼은 턴. 화면이 늦은 응답을 가릴 때 쓴다. */
  turnId: string | null
  suggestions: ReplySuggestionItem[]
  suggestionSetId: string | null
  /** `unavailable` 일 때의 공개 어휘(TIMEOUT·INVALID_OUTPUT…). 그 외에는 null. */
  reasonCode: string | null
  retryAfterMs: number | null
  basedOnTurnNo: number | null
  runId: string | null
}

export const replySuggestionsApi = {
  /** POST `{}` — 확정 직후 한 번. 202 면 `generating` 이다. */
  request: async (
    characterRef: string,
    turnId: string,
    signal?: AbortSignal,
  ): Promise<ReplySuggestionsResponse> =>
    parse(
      await apiFetch<unknown>(path(characterRef, turnId), {
        method: 'POST',
        body: {},
        auth: 'required',
        cache: 'no-store',
        signal,
      }),
    ),

  /** 같은 경로 GET — 읽기만 한다. 실행을 새로 시작하지 않는다. */
  confirm: async (
    characterRef: string,
    turnId: string,
    signal?: AbortSignal,
  ): Promise<ReplySuggestionsResponse> =>
    parse(
      await apiFetch<unknown>(path(characterRef, turnId), {
        auth: 'required',
        cache: 'no-store',
        signal,
      }),
    ),
}

function path(characterRef: string, turnId: string): string {
  return `/api/v1/conversations/${encodeURIComponent(characterRef)}/turns/${encodeURIComponent(turnId)}/reply-suggestions`
}

/**
 * 서버 본문 → 응답. 모르는 status 나 빈 항목은 버리고, 알 수 없는 status 는 `unavailable` 로
 * 낮춘다 — 화면이 그걸 보고 추천만 감추면 되고, 구·신 배포가 섞여도 대화는 그대로 돈다.
 */
function parse(raw: unknown): ReplySuggestionsResponse {
  const object = raw && typeof raw === 'object' ? (raw as Record<string, unknown>) : {}
  const status = stringOrNull(object.status)
  const suggestions: ReplySuggestionItem[] = []
  if (Array.isArray(object.suggestions)) {
    for (const entry of object.suggestions) {
      if (!entry || typeof entry !== 'object') continue
      const item = entry as Record<string, unknown>
      const id = stringOrNull(item.id)
      const text = stringOrNull(item.text)
      if (id && text) suggestions.push({ id, text })
    }
  }
  return {
    status: status && KNOWN_STATUSES.has(status) ? (status as ReplySuggestionStatus) : 'unavailable',
    turnId: stringOrNull(object.turnId),
    suggestions,
    suggestionSetId: stringOrNull(object.suggestionSetId),
    reasonCode: stringOrNull(object.reasonCode),
    retryAfterMs: numberOrNull(object.retryAfterMs),
    basedOnTurnNo: numberOrNull(object.basedOnTurnNo),
    runId: stringOrNull(object.runId),
  }
}

function stringOrNull(value: unknown): string | null {
  return typeof value === 'string' && value.length > 0 ? value : null
}

function numberOrNull(value: unknown): number | null {
  return typeof value === 'number' && Number.isFinite(value) ? value : null
}

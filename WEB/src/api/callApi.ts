import { apiFetch } from './client'
import { memberApi } from './memberApi'
import { tokenStore } from './tokenStore'
import { getLocale } from '../i18n/locale'
import { CALL_END_TIMEOUT_MS, FOLLOWUP_CLIP_TIMEOUT_MS } from '../config/constants'
import type {
  CallAction,
  CallActionList,
  CallActionPurchase,
  CallActionsResponse,
  CallClips,
  CallDetailResponse,
  CallEndResponse,
  CallStartResponse,
  CallTickResponse,
  FollowupPick,
} from './types'

/**
 * 실제 대화문은 건드리지 않고 영상 판독기에만 초성 표현의 뜻을 보충한다.
 * 현재 배포된 판독기는 `닥쳐`는 화남으로 잡지만 `ㄷㅊ`은 평범한 말로 놓친다.
 */
function clipContextUserMessage(value: string): string {
  const trimmed = value.trim()
  return trimmed === 'ㄷㅊ' ? 'ㄷㅊ (닥쳐)' : trimmed
}

/**
 * iOS `CallClipsAPI` + `CallActionAPI` + `CallSessionAPI` + `FollowupClipAPI` 를 하나로 묶었다.
 * 넷 다 통화 화면 하나가 쓰는 것이라 파일을 나눠 봐야 찾기만 번거롭다.
 */
export const callApi = {
  /**
   * GET /api/v1/characters/{id}/call-clips
   * `stage` 를 주면 그 단계 세트. 서버에 그 단계가 없으면 아래 단계로 내려온다(ADR-0015) —
   * 응답의 `stage` 가 요청값과 다르면 그 뜻이다.
   */
  clips: (characterId: number, stage?: number | null, signal?: AbortSignal) =>
    apiFetch<CallClips>(`/api/v1/characters/${characterId}/call-clips`, {
      query: { stage: stage ?? undefined },
      auth: 'optional',
      signal,
    }),

  /**
   * GET /api/v1/characters/{id}/special-clips — 행동 시트.
   * 단계마다 의상·장소가 통째로 다르므로 화면이 고른 값을 반드시 넘긴다.
   */
  actions: async (
    characterId: number,
    stage?: number | null,
    signal?: AbortSignal,
  ): Promise<CallAction[]> => (await callApi.actionList(characterId, stage, signal)).actions,

  /**
   * 행동 목록과 시트 전체 잠금(`locked_reason`, 2026-10-21). 여자친구 전이면 "girlfriend_required" —
   * 시트가 통째로 잠긴다. 옛 서버는 두 필드를 보내지 않아 null 로 온다.
   */
  actionList: async (
    characterId: number,
    stage?: number | null,
    signal?: AbortSignal,
  ): Promise<CallActionList> => {
    const response = await apiFetch<CallActionsResponse>(
      `/api/v1/characters/${characterId}/special-clips`,
      { query: { stage: stage ?? undefined }, auth: 'optional', signal },
    )
    return {
      actions: response.actions ?? [],
      girlfriend: typeof response.girlfriend === 'boolean' ? response.girlfriend : null,
      lockedReason: typeof response.locked_reason === 'string' ? response.locked_reason : null,
    }
  },

  /** 유료 특별행동 한 편을 크레딧으로 영구 해금한다. */
  purchaseAction: (
    characterId: number,
    assetRef: string,
    expectedCreditPrice: number,
    idempotencyKey: string,
  ) =>
    apiFetch<CallActionPurchase>(
      `/api/v1/characters/${characterId}/special-clips/${encodeURIComponent(assetRef)}/purchase`,
      {
        method: 'POST',
        body: { expected_credit_price: expectedCreditPrice },
        auth: 'required',
        headers: { 'Idempotency-Key': idempotencyKey },
      },
    ),

  /** POST /api/v1/conversations/{id}/calls — 이번 판이 몇 단계에 도전하는지를 서버가 박아 둔다. */
  start: async (characterId: number) => {
    if (tokenStore.isGuest) await memberApi.syncGuestPreferences(getLocale())
    await memberApi.waitForPreferences()
    return apiFetch<CallStartResponse>(`/api/v1/conversations/${characterId}/calls`, {
      method: 'POST',
      body: {},
      auth: 'required',
    })
  },

  /**
   * POST /api/v1/calls/{id}/tick — 여자친구 통화의 다음 1분을 산다(2026-10-21 계약).
   * 이용권이 남아 있으면 그대로 200, 끝났으면 1분치를 내고 200, 모자라면 402 INSUFFICIENT_CREDIT.
   * 여자친구 통화가 아니거나 가격 0 이면 `per_minute: 0, billed_until: null`.
   */
  tick: (callId: number, signal?: AbortSignal) =>
    apiFetch<CallTickResponse>(`/api/v1/calls/${callId}/tick`, {
      method: 'POST',
      body: {},
      auth: 'required',
      signal,
    }),

  /**
   * POST /api/v1/calls/{id}/end — 성패를 알린다. 성공이면 서버가 단계를 올리고 새 값을 준다.
   * 성패 판정은 아직 서버가 하지 않아 앱이 알려 준다(ADR-0015).
   */
  end: (callId: number, missionCleared: boolean) =>
    apiFetch<CallEndResponse>(`/api/v1/calls/${callId}/end`, {
      method: 'POST',
      body: { mission_cleared: missionCleared },
      auth: 'required',
      // 정산은 chat-svc 가 관계 4축을 재는 일이라 실측 15.7초가 걸린다. 기본 15초면 매번
      // 타임아웃이라 결말 영상·final_dialogue 를 잃는다(iOS CallSessionAPI 60s).
      timeoutMs: CALL_END_TIMEOUT_MS,
    }),

  /**
   * POST /api/v1/calls/{id}/abandon — 정산 없이 판을 닫는다(iOS aa36697). **"통화 종료"로 직접 끊었을
   * 때만** 부른다 — 다음 진입은 새 판이다.
   *
   * `end` 로 대신할 수 없다: 그쪽은 정산 경로라 결과가 나오고, 이야기가 모자란 판은 언제나 실패로
   * 판정된다. 그냥 나가는 것(뒤로가기·탭 닫기)은 `leave` 다.
   *
   * 응답을 기다리지 않는다. 나가는 동작이 네트워크에 매달리면 안 되고, 닫히지 않아도 다음 진입에서
   * 이어질 뿐 데이터가 깨지지는 않는다. 오류는 삼킨다.
   */
  abandon: (callId: number): void => {
    void apiFetch<unknown>(`/api/v1/calls/${callId}/abandon`, {
      method: 'POST',
      body: {},
      auth: 'required',
    }).catch(() => {})
  },

  /**
   * 포기를 **기다린다**. "처음부터 다시"는 판이 닫힌 뒤에 새로 걸어야 한다 — 닫히기 전에 걸면
   * 서버가 같은 판을 돌려줘 또 이어진다. 실패하면 false.
   */
  abandonAndWait: async (callId: number): Promise<boolean> => {
    try {
      await apiFetch<unknown>(`/api/v1/calls/${callId}/abandon`, {
        method: 'POST',
        body: {},
        auth: 'required',
      })
      return true
    } catch {
      return false
    }
  },

  /**
   * POST /api/v1/calls/{id}/leave — 통화 화면을 떠난다. **판은 닫지 않는다**(api-svc 3ba5ad4).
   *
   * 서버는 통화를 active 로, run 을 열린 채로 두고 타임라인에 `call_leave` 마커만 남긴다. 다음
   * `start` 가 같은 call_id·같은 run 으로 돌아와 남은 턴을 잇는다(이어하기). 판이 끝나는 길은
   * 고백(`end`)과 직접 끊기(`abandon`)뿐이다.
   *
   * 멱등이고 응답을 기다리지 않는다 — 유실돼도 다음 진입은 어차피 같은 통화로 돌아간다.
   * 탭을 닫는 중(pagehide)에도 나가도록 `keepalive` 를 실을 수 있다.
   */
  leave: (callId: number, options: { keepalive?: boolean } = {}): void => {
    void apiFetch<unknown>(`/api/v1/calls/${callId}/leave`, {
      method: 'POST',
      auth: 'required',
      keepalive: options.keepalive,
    }).catch(() => {})
  },

  /**
   * GET /api/v1/calls/{id} — 통화 하나와 그 run 의 전사·남은 턴. 이어하기로 돌아왔을 때
   * 지난 대화를 다시 깔고, 단계 화면에서 "이어서 하기"를 그릴지 가르는 데 쓴다.
   */
  detail: (callId: number, signal?: AbortSignal) =>
    apiFetch<CallDetailResponse>(`/api/v1/calls/${callId}`, { auth: 'required', signal }),

  /**
   * POST /api/v1/characters/{id}/followup-clip
   *
   * 말하기 뒤에 이어 붙일 클립을 서버가 고른다. 답변에 끼워 오지 않는 이유는 지연이다 —
   * 이 클립은 말이 끝난 **뒤에야** 쓰이므로 답변을 붙잡을 이유가 없다. 실패는 조용히 삼킨다
   * (클립이 없어도 대기 영상이 계속 돌아 화면이 비지 않는다).
   */
  pickFollowupClip: async (
    characterId: number,
    replyText: string,
    options: { userMessage?: string | null; stage?: number | null; signal?: AbortSignal } = {},
  ): Promise<FollowupPick | null> => {
    const { userMessage, stage, signal } = options
    if (replyText.trim().length === 0) return null
    const body: Record<string, unknown> = { reply_text: replyText }
    // 사용자 발화도 함께 넘긴다(iOS FollowupClipAPI.pick) — 맥락이 있어야 잘 고른다.
    if (userMessage && userMessage.length > 0) body.user_message = clipContextUserMessage(userMessage)
    if (stage != null) body.stage = stage
    try {
      return await apiFetch<FollowupPick>(`/api/v1/characters/${characterId}/followup-clip`, {
        method: 'POST',
        body,
        auth: 'required',
        timeoutMs: FOLLOWUP_CLIP_TIMEOUT_MS,
        signal,
      })
    } catch {
      return null
    }
  },
}

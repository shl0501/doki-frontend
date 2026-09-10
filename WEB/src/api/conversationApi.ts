import { apiFetch, ApiError } from './client'
import { SEND_MESSAGE_TIMEOUT_MS } from '../config/constants'
import { sortConversationHistory } from '../domain/conversationHistory'
import type {
  ConversationListResponse,
  ConversationMessage,
  ConversationMessagesResponse,
  ConversationRow,
  SendMessageResponse,
} from './types'

/** iOS `ConversationAPI.swift` 대응. */
export const conversationApi = {
  /**
   * POST /api/v1/conversations/{character_id}/messages
   *
   * `stage` 를 안 보내면 서버가 1단계 세트에서 반응·발화를 고른다 — 대기 영상은 이 단계
   * 것이라 클립이 넘어갈 때 의상이 바뀐다. 화면이 고른 값을 반드시 넘긴다.
   *
   * `ttsClientId` 는 **WebRTC 회선이 실제로 연결됐을 때만** 넘긴다. 넘기면 서버가 mp3 를
   * 만들지 않으므로(4초 절약), 회선이 죽어 있으면 소리가 아예 안 난다.
   *
   * 한 턴이 7~12초라 타임아웃이 60초다(기본 15초로는 정상 응답이 잘린다).
   */
  send: (
    characterId: number,
    message: string,
    options: {
      stage?: number | null
      ttsClientId?: string | null
      signal?: AbortSignal
    } = {},
  ): Promise<SendMessageResponse> => {
    const trimmed = message.trim()
    if (trimmed.length === 0) {
      return Promise.reject(new ApiError('메시지를 입력해 주세요.', 0))
    }

    const body: Record<string, unknown> = { message: trimmed }
    if (options.stage != null) body.stage = options.stage
    if (options.ttsClientId) body.tts_client_id = options.ttsClientId

    return apiFetch<SendMessageResponse>(`/api/v1/conversations/${characterId}/messages`, {
      method: 'POST',
      body,
      auth: 'required',
      timeoutMs: SEND_MESSAGE_TIMEOUT_MS,
      signal: options.signal,
    })
  },

  /** GET /api/v1/conversations — 내 대화 목록. 인증 필수(토큰 없으면 401). */
  list: async (signal?: AbortSignal): Promise<ConversationRow[]> => {
    const response = await apiFetch<ConversationListResponse>('/api/v1/conversations', {
      auth: 'required',
      signal,
    })
    return response.conversations ?? []
  },

  /**
   * GET /api/v1/conversations/{id}/messages
   * 응답 순서에 기대지 않는다 — `created_at` 오름차순으로 정렬해서 돌려준다(iOS f1d734b).
   * 예전 주석은 "최신순으로 오니 뒤집는다"였는데 실제 응답은 오래된 순이라 방을 다시 열면 거꾸로 쌓였다.
   */
  messages: async (
    characterId: number,
    limit = 30,
    signal?: AbortSignal,
  ): Promise<ConversationMessage[]> => {
    const response = await apiFetch<ConversationMessagesResponse>(
      `/api/v1/conversations/${characterId}/messages`,
      { query: { limit }, auth: 'required', signal },
    )
    return sortConversationHistory(response.messages ?? [])
  },
}

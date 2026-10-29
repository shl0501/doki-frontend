import { apiFetch } from './client'
import { sortConversationHistory } from '../domain/conversationHistory'
import type {
  ConversationListResponse,
  ConversationMessage,
  ConversationMessagesResponse,
  ConversationRow,
} from './types'

/** iOS `ConversationAPI.swift` 대응. */
export const conversationApi = {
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

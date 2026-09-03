import { apiFetch } from './client'

/**
 * 신고·차단 — iOS `ModerationAPI.swift` 대응. App Store 1.2 대응(부적절 콘텐츠 신고와 캐릭터 차단).
 *
 * iOS 와 같이 **성패 불리언만** 돌려주고 실패 사유는 구분하지 않는다. 화면은 "접수됐다/실패했다"
 * 두 갈래만 있다.
 */

export type ReportTarget = 'message' | 'shorts' | 'gallery' | 'character'

export interface ReportInput {
  target: ReportTarget
  targetId: number
  reason: string
  detail?: string
  /** 대화 메시지 신고일 때 원문. 이력이 지워져도 서버에서 검토할 수 있게 같이 보낸다. */
  snapshot?: string
}

export interface BlockedCharacter {
  character_id: number
  name: string | null
}

const MODERATION_TIMEOUT_MS = 10_000

async function send(path: string, method: 'POST' | 'DELETE', body?: unknown): Promise<boolean> {
  try {
    await apiFetch<void>(path, { method, body, auth: 'required', timeoutMs: MODERATION_TIMEOUT_MS })
    return true
  } catch {
    return false
  }
}

export const moderationApi = {
  /** POST /api/v1/reports {target_type, target_id, reason, detail?, snapshot?} */
  report: (input: ReportInput): Promise<boolean> => {
    const body: Record<string, unknown> = {
      target_type: input.target,
      target_id: input.targetId,
      reason: input.reason,
    }
    if (input.detail && input.detail.length > 0) body.detail = input.detail
    if (input.snapshot && input.snapshot.length > 0) body.snapshot = input.snapshot
    return send('/api/v1/reports', 'POST', body)
  },

  /** POST /api/v1/characters/{id}/block */
  block: (characterId: number): Promise<boolean> =>
    send(`/api/v1/characters/${characterId}/block`, 'POST'),

  /** DELETE /api/v1/characters/{id}/block */
  unblock: (characterId: number): Promise<boolean> =>
    send(`/api/v1/characters/${characterId}/block`, 'DELETE'),

  /** GET /api/v1/members/me/blocks → {blocks:[…]}. 실패 시 `[]`. */
  blockedCharacters: async (): Promise<BlockedCharacter[]> => {
    try {
      const response = await apiFetch<{ blocks?: BlockedCharacter[] }>('/api/v1/members/me/blocks', {
        auth: 'required',
        timeoutMs: MODERATION_TIMEOUT_MS,
      })
      return Array.isArray(response?.blocks) ? response.blocks : []
    } catch {
      return []
    }
  },
}

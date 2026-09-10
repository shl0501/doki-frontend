import { apiFetch, apiFetchBlob } from './client'
import { VOICE_REPLAY_TIMEOUT_MS } from '../config/constants'

/**
 * 지나간 캐릭터 대사를 다시 듣는다 — api-svc 가 원장에 남겨 둔 조각(wav)을 순서대로 받아 온다.
 *
 * 회선(WebRTC)으로 흘러간 소리는 남지 않는다. 그래서 **파일 폴백과 달리 주소를 미리 알 수 없고**,
 * 턴 id 로 목록을 먼저 물어야 한다:
 *   GET …/turns/{turnId}/voice              → { turn_no, parts: [{ seq, url }] }
 *   GET …/turns/{turnId}/voice/parts/{seq}  → audio/wav 바이트 (Bearer 필수)
 *
 * 조각 주소는 인증이 필요해서 `<audio src>` 에 그대로 못 건다 — 바이트로 받아 objectURL 로 튼다.
 *
 * 오류 코드는 `ApiError.code` 로 그대로 올라간다:
 *   404 VOICE_TURN_NOT_FOUND · 409 VOICE_TURN_NOT_READY(retryable) ·
 *   503 VOICE_REPLAY_UNAVAILABLE / VOICE_SERVICE_UNAVAILABLE
 */
export const VOICE_TURN_NOT_FOUND = 'VOICE_TURN_NOT_FOUND'
export const VOICE_TURN_NOT_READY = 'VOICE_TURN_NOT_READY'

interface VoiceTurnManifest {
  turn_no?: number
  parts?: { seq?: number; url?: string }[]
}

/**
 * 한 턴의 소리 조각을 `seq` 순서대로 받는다. 한 조각이라도 실패하면 그대로 던진다 —
 * 중간이 빈 채로 이어 틀면 말이 잘려 들린다.
 */
export async function fetchTurnVoice(
  characterId: number,
  turnId: string,
  signal?: AbortSignal,
): Promise<Blob[]> {
  const base = `/api/v1/conversations/${characterId}/turns/${encodeURIComponent(turnId)}/voice`
  const manifest = await apiFetch<VoiceTurnManifest>(base, {
    auth: 'required',
    timeoutMs: VOICE_REPLAY_TIMEOUT_MS,
    signal,
  })

  const parts = (manifest.parts ?? [])
    .map((part) => ({ seq: part.seq ?? 0, url: part.url ?? '' }))
    .filter((part) => part.url.length > 0)
    .sort((a, b) => a.seq - b.seq)

  const blobs: Blob[] = []
  for (const part of parts) {
    blobs.push(await apiFetchBlob(part.url, { auth: 'required', timeoutMs: VOICE_REPLAY_TIMEOUT_MS, signal }))
  }
  return blobs
}

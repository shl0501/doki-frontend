import { GIRLFRIEND_STAGE_FALLBACK } from './remoteConfigValues.ts'

/**
 * 통화 진입 경로 — iOS `CallEntryPolicy.swift` 대응.
 *
 * 관계 캐시와 서버 응답을 **max 로 병합**한다(캐시가 여자친구인데 서버가 0 을 주면 캐시를 믿는다).
 * 둘 다 없으면 `null` — 콜드 스타트라 프로필 조회가 끝날 때까지 기다려야 한다는 뜻이다.
 * 예전 웹은 로컬 스토어만 보고 즉시 갈랐기 때문에 콜드 스타트의 여자친구가 픽커로 갔다.
 *
 * 여자친구 단계 번호는 원격 설정(`game.girlfriend_stage`)이라 호출부가 넣는다.
 */
export type CallEntryRoute = 'stagePicker' | 'girlfriend'

export function routeForCall(
  cachedStage: number | null,
  serverStage: number | null,
  girlfriendStage: number = GIRLFRIEND_STAGE_FALLBACK,
): CallEntryRoute | null {
  if (cachedStage === null && serverStage === null) return null
  const effective =
    cachedStage !== null && serverStage !== null
      ? Math.max(cachedStage, serverStage)
      : (cachedStage ?? serverStage ?? 0)
  return effective === girlfriendStage ? 'girlfriend' : 'stagePicker'
}

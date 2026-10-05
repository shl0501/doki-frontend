import { GIRLFRIEND_STAGE_FALLBACK } from './remoteConfigValues.ts'

/**
 * 채팅방 진입 판단. 서버 프로필 단계와 기기에 남은 단계 중 큰 쪽이 여자친구 단계 이상일 때만 들어간다.
 * 프로필 화면의 effectiveStage와 같은 규칙이다.
 *
 * `girlfriendStage` 는 원격 설정 `game.girlfriend_stage` — 호출부가 `remoteConfig.girlfriendStage()` 로 넣는다.
 */
export function chatRoomAccess(
  serverStage: number | undefined,
  cachedStage: number | null,
  girlfriendStage: number = GIRLFRIEND_STAGE_FALLBACK,
): 'allowed' | 'locked' {
  return Math.max(serverStage ?? 0, cachedStage ?? 0) >= girlfriendStage ? 'allowed' : 'locked'
}

import { GIRLFRIEND_STAGE } from '../config/constants.ts'

/**
 * 채팅방 진입 판단. 서버 프로필 단계와 기기에 남은 단계 중 큰 쪽이 여자친구 단계 이상일 때만 들어간다.
 * 프로필 화면의 effectiveStage와 같은 규칙이다.
 */
export function chatRoomAccess(serverStage: number | undefined, cachedStage: number | null): 'allowed' | 'locked' {
  return Math.max(serverStage ?? 0, cachedStage ?? 0) >= GIRLFRIEND_STAGE ? 'allowed' : 'locked'
}

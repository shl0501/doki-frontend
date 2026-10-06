/**
 * 프로필 요청 실패를 화면 상태로 가른다.
 *
 * 성인 전용 캐릭터는 서버(require_character)가 403 과 `detail.code` 로 이유를 알려 준다.
 * 이 403 은 다시 시도해도 풀리지 않으므로 연결 오류(재시도)와 섞지 않는다.
 */
export type ProfileFailure =
  | 'notFound'
  | 'identityRequired'
  | 'selfDeclareRequired'
  | 'regionBlocked'
  | 'adultRequired'
  | 'unavailable'
  | 'error'

export function classifyProfileFailure(status: number, code: string | null): ProfileFailure {
  if (status === 404) return 'notFound'
  if (status === 403) {
    if (code === 'IDENTITY_VERIFICATION_REQUIRED') return 'identityRequired'
    if (code === 'ADULT_REQUIRED') return 'adultRequired'
    // 해외 접속(2026-10-07): 18세 이상 자기 신고 · 이 지역에서는 불가.
    if (code === 'ADULT_SELF_DECLARATION_REQUIRED') return 'selfDeclareRequired'
    if (code === 'REGION_RESTRICTED') return 'regionBlocked'
    return 'unavailable'
  }
  return 'error'
}

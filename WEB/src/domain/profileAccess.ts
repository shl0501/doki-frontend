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

/** 프로필을 못 그리는 상태별 문구(번역 키). 화면이 t() 로 그린다. 'error' 만 재시도하고, 나머지는 재시도로 풀리지 않는다. */
export const PROFILE_FAILURE_VIEWS: Record<ProfileFailure, { icon: string; title: string; body: string; action: string }> = {
  notFound: {
    icon: 'person_off',
    title: 'profile.failure.notFoundTitle',
    body: 'profile.failure.notFoundBody',
    action: 'common.goExplore',
  },
  identityRequired: {
    icon: 'lock',
    title: 'profile.failure.identityTitle',
    body: 'profile.failure.identityBody',
    action: 'identity.goVerify',
  },
  selfDeclareRequired: {
    icon: 'lock',
    title: 'adultGate.selfDeclare.profileTitle',
    body: 'adultGate.selfDeclare.profileBody',
    action: 'adultGate.selfDeclare.cta',
  },
  regionBlocked: {
    icon: 'public_off',
    title: 'adultGate.blocked.lockTitle',
    body: 'adultGate.blocked.message',
    action: 'common.goExplore',
  },
  adultRequired: {
    icon: 'lock',
    title: 'profile.failure.unavailableTitle',
    body: 'profile.failure.unavailableBody',
    action: 'common.goExplore',
  },
  unavailable: {
    icon: 'lock',
    title: 'profile.failure.unavailableTitle',
    body: 'profile.failure.unavailableBody',
    action: 'common.goExplore',
  },
  error: {
    icon: 'wifi_off',
    title: 'profile.loadFailed',
    body: 'common.checkConnection',
    action: 'common.retry',
  },
}

/** 위 표가 `t(view.title)` 처럼 변수로 넘기는 키 — 커버리지 테스트가 펼친다. */
export const PROFILE_FAILURE_KEYS: readonly string[] = Object.values(PROFILE_FAILURE_VIEWS).flatMap((view) => [view.title, view.body, view.action])

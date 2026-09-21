import { apiFetch } from './client'
import type { MemberMe, MemberPreferencesUpdate, MemberProfileUpdate } from './types'

/** iOS `MemberAPI.swift` 대응. 크레딧 잔액의 유일한 출처다(별도 credits API 는 안 쓴다). */
export const memberApi = {
  /** GET /api/v1/members/me */
  me: (signal?: AbortSignal) =>
    apiFetch<MemberMe>('/api/v1/members/me', { auth: 'required', signal }),

  /**
   * PATCH /api/v1/members/me — 가입 직후·프로필 수정에서 닉네임·생년월일·성별 저장.
   *
   * `birth_date` 는 "yyyy-MM-dd" 문자열 그대로 보낸다(`<input type="date">` 값). Date 로 바꿨다
   * 되돌리면 타임존 때문에 하루가 밀린다. 400 이면 서버 검증(만 16세 등) 메시지가 `ApiError.message`
   * 에 그대로 실려 온다 — 화면은 그걸 그대로 띄운다(iOS ProfileError.rejected).
   */
  updateProfile: (body: MemberProfileUpdate, signal?: AbortSignal) =>
    apiFetch<MemberMe>('/api/v1/members/me', { method: 'PATCH', body, auth: 'required', signal }),

  updatePreferences: (body: MemberPreferencesUpdate, signal?: AbortSignal) =>
    apiFetch<{ preferred_locale: string }>('/api/v1/members/me/preferences', {
      method: 'PATCH', body, auth: 'required', signal,
    }),

  /** DELETE /api/v1/members/me — 회원 탈퇴. 서버 삭제가 성공해야 로컬 로그아웃한다. */
  deleteMe: (signal?: AbortSignal) =>
    apiFetch<void>('/api/v1/members/me', { method: 'DELETE', auth: 'required', signal }),
}

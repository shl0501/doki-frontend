import { create } from 'zustand'
import { identityVerificationApi } from '../api/identityVerificationApi'

/**
 * 성인 콘텐츠 노출 상태. 서버는 웹에 ADULT 항목을 목록까지는 내려 주되(플랫폼 축),
 * 재생·통화 같은 소비는 인증 성인에게만 연다. 이 저장소는 그 앞단 —
 * "이 사용자에게 ADULT 항목을 흐림 처리해야 하는가"만 답한다.
 *
 * 기본은 잠금(fail closed)이다. 게스트·미인증·조회 실패 전부 잠긴 쪽으로 떨어진다.
 * 어차피 소비는 서버가 다시 막으므로, 여기가 틀려도 화면이 흐릴 뿐 새지 않는다.
 */
interface AudienceState {
  adultVerified: boolean
  /** 인증 주체가 바뀔 때(App.tsx) 서버 기록으로 다시 맞춘다. */
  refresh: (isMember: boolean) => Promise<void>
  /** 본인인증 완료 화면이 성공 직후 부른다 — 재조회 없이 즉시 풀린다. */
  markAdultVerified: () => void
}

export const useAudienceStore = create<AudienceState>((set) => ({
  adultVerified: false,

  refresh: async (isMember) => {
    if (!isMember) {
      set({ adultVerified: false })
      return
    }
    try {
      const identity = await identityVerificationApi.me()
      set({ adultVerified: identity.verified && identity.is_adult })
    } catch {
      set({ adultVerified: false })
    }
  },

  markAdultVerified: () => set({ adultVerified: true }),
}))

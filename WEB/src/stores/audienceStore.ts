import { create } from 'zustand'
import { identityVerificationApi, type AdultGate } from '../api/identityVerificationApi'

/**
 * 성인 콘텐츠 노출 상태. 서버는 웹에 ADULT 항목을 목록까지는 내려 주되(플랫폼 축),
 * 재생·통화 같은 소비는 성인 자격이 있는 회원에게만 연다. 이 저장소는 그 앞단 —
 * "이 사용자에게 ADULT 항목을 흐림 처리해야 하는가"와 "잠금 위에 무엇을 그릴까"를 답한다.
 *
 * 성인 자격은 접속 지역마다 다르다(서버 `adult_gate`, 2026-10-07).
 * - identity: 국내 — 휴대폰 본인인증
 * - self_declare: 해외 — "18세 이상입니까?" 확인
 * - blocked: 이 지역에서는 볼 수 없음
 *
 * 게스트·비로그인도 서버의 adult_gate를 조회한다. 인증 요구가 꺼져 있으면 미인증이어도
 * null을 받고 열린다. 지역·확인된 미성년 제한은 서버가 계속 판정하며 조회 실패는 잠근다.
 */
interface AudienceState {
  adultVerified: boolean
  viewerCountry: string | null
  /** 잠금 안내 종류. adultVerified 이면 null. */
  adultGate: AdultGate | null
  /** 전역 안내 시트(자기 신고·지역 차단)가 열려 있으면 그 종류. */
  gatePrompt: 'self_declare' | 'blocked' | 'underage' | null
  /** 자기 신고가 끝났을 때 부를 것. 없으면 페이지를 다시 불러온다. */
  onGateCleared: (() => void) | null
  /** 인증 주체가 바뀔 때(App.tsx) 서버 기록으로 다시 맞춘다. */
  refresh: (isMember: boolean) => Promise<void>
  /** 본인인증 완료 화면이 성공 직후 부른다 — 재조회 없이 즉시 풀린다. */
  markAdultVerified: () => void
  openGatePrompt: (kind: 'self_declare' | 'blocked' | 'underage', onCleared?: () => void) => void
  closeGatePrompt: () => void
  /** "예"를 눌렀을 때 — 서버에 신고하고 상태를 다시 맞춘다. 열렸으면 true. */
  declareAdult: () => Promise<boolean>
}

// 늦게 도착한 예전 조회가 로그아웃·연령 확인 결과를 덮어쓰지 못하게 한다.
let refreshSequence = 0

export const useAudienceStore = create<AudienceState>((set, get) => ({
  adultVerified: false,
  viewerCountry: null,
  adultGate: 'identity',
  gatePrompt: null,
  onGateCleared: null,

  refresh: async (_isMember) => {
    const sequence = ++refreshSequence
    // 계정 전환 중에는 이전 회원의 자격·열려 있던 확인 시트를 물려주지 않는다.
    set({ adultVerified: false, adultGate: 'identity', viewerCountry: null, gatePrompt: null, onGateCleared: null })
    try {
      const identity = await identityVerificationApi.me()
      if (sequence !== refreshSequence) return
      if (identity.adult_gate !== undefined) {
        const gate = identity.adult_gate ?? null
        set({ adultVerified: gate === null, adultGate: gate, viewerCountry: identity.viewer_country ?? null })
        return
      }
      // 옛 서버 — 본인인증만 본다.
      const verified = identity.verified && identity.is_adult
      set({ adultVerified: verified, adultGate: verified ? null : 'identity', viewerCountry: identity.viewer_country ?? null })
    } catch {
      if (sequence !== refreshSequence) return
      set({ adultVerified: false, adultGate: 'identity', viewerCountry: null })
    }
  },

  markAdultVerified: () => {
    ++refreshSequence
    set({ adultVerified: true, adultGate: null })
  },

  openGatePrompt: (kind, onCleared) => set({ gatePrompt: kind, onGateCleared: onCleared ?? null }),

  closeGatePrompt: () => set({ gatePrompt: null, onGateCleared: null }),

  declareAdult: async () => {
    const result = await identityVerificationApi.selfDeclareAdult()
    const gate = result.adult_gate ?? null
    const cleared = get().onGateCleared
    set({ adultVerified: gate === null, adultGate: gate, gatePrompt: null, onGateCleared: null })
    if (gate === null) {
      // 잠긴 채 받은 목록(원본 주소 없음)을 다시 받아야 한다. 화면이 따로 할 일을 넘기지
      // 않았으면 페이지를 다시 불러온다 — 통화 화면처럼 끊기면 안 되는 곳만 콜백을 준다.
      if (cleared) cleared()
      else window.location.reload()
    }
    return gate === null
  },
}))

import { create } from 'zustand'

/**
 * 약관 동의 기록 — iOS `ConsentStore.swift` 대응.
 *
 * 지금은 기기(localStorage)에만 저장하고, 백엔드 동의 API 가 생기면
 * `completeConsent` 안에서 서버 전송을 추가한다.
 *
 * 계정별로 저장한다. 한 기기에서 계정을 갈아타면(게스트→로그인, 계정 전환)
 * 남의 동의를 물려받으면 안 된다. 게스트는 memberId 가 없어 이 게이트를 안 거친다.
 *
 * 재동의 기준 버전은 서버(`GET /api/v1/terms` 의 consent_version)가 원본이고, 아직 못 받아
 * 왔으면 1 로 본다 — 약관 개정은 서버 DB 에 새 버전 행을 추가하는 것으로 전 사용자 재동의를
 * 트리거한다. 앱에 상수를 박아 두지 않는다.
 *
 * zustand 로 감싼 이유는 AuthGate 가 동의 완료 순간 다시 그려져야 해서다 —
 * localStorage 쓰기만으로는 React 에 신호가 없다.
 */

const SERVER_VERSION_KEY = 'dokilabs.consent.serverVersion'

interface ConsentRecord {
  version: number
  agreedAt: string
  marketingOptIn: boolean
}

function storageKey(memberId: number): string {
  return `dokilabs.consent.${memberId}`
}

function readRecord(memberId: number): ConsentRecord | null {
  try {
    const raw = localStorage.getItem(storageKey(memberId))
    if (!raw) return null
    const parsed = JSON.parse(raw) as ConsentRecord
    return typeof parsed.version === 'number' ? parsed : null
  } catch {
    return null
  }
}

function writeRecord(memberId: number, record: ConsentRecord) {
  try {
    localStorage.setItem(storageKey(memberId), JSON.stringify(record))
  } catch {
    /* Safari 프라이빗 모드 — 이번 세션 동안은 revision 으로 통과된다 */
  }
}

function readServerVersion(): number {
  try {
    const raw = localStorage.getItem(SERVER_VERSION_KEY)
    const value = raw === null ? 0 : Number.parseInt(raw, 10)
    return Number.isFinite(value) ? value : 0
  } catch {
    return 0
  }
}

interface ConsentState {
  /** 기록이 바뀔 때마다 올라간다. 구독자는 이걸 물어 다시 계산한다. */
  revision: number
  /** 이번 세션에서 동의를 마친 계정(저장 실패 대비 메모리 폴백). */
  sessionAgreed: Set<number>
  /** 서버가 준 재동의 기준 버전. 저장소가 막혀 있을 때의 메모리 사본. */
  serverVersion: number

  /** 재동의 기준 버전 = max(1, 서버값). */
  currentVersion: () => number
  updateServerConsentVersion: (version: number) => void
  /** 필수 약관에 현재 버전으로 동의했는가. */
  hasAgreedRequiredTerms: (memberId: number) => boolean
  /**
   * 동의 화면을 띄워야 하는가(iOS AuthManager.requiresTermsConsent).
   * 이 기기에 기록이 있으면 버전만 본다 — 약관이 개정되면(서버 버전 상승) 재동의.
   * 기록이 없어도 기존 회원이면 다시 묻지 않는다. 계정이 존재한다는 것 자체가 가입 때
   * 동의를 거쳤다는 뜻이다 — 동의 기록이 기기에만 남는 지금 구조에서 재설치·기기 변경·
   * 재로그인마다 동의가 또 뜨던 원인. 서버 저장이 생기면 이 규칙은 서버 기록 조회로 바뀐다.
   */
  requiresConsent: (memberId: number, isNewUser: boolean) => boolean
  completeConsent: (memberId: number, marketingOptIn: boolean) => void
  marketingOptIn: (memberId: number) => boolean
  setMarketingOptIn: (memberId: number, optIn: boolean) => void
  /** 회원 탈퇴 시 호출. 같은 기기에서 재가입하면 새로 동의받아야 한다. */
  clear: (memberId: number) => void
}

export const useConsentStore = create<ConsentState>((set, get) => ({
  revision: 0,
  sessionAgreed: new Set<number>(),
  serverVersion: readServerVersion(),

  currentVersion: () => Math.max(1, get().serverVersion),

  updateServerConsentVersion: (version) => {
    if (!Number.isFinite(version) || version === get().serverVersion) return
    try {
      localStorage.setItem(SERVER_VERSION_KEY, String(version))
    } catch {
      /* 무시 */
    }
    set((state) => ({ serverVersion: version, revision: state.revision + 1 }))
  },

  hasAgreedRequiredTerms: (memberId) => {
    if (get().sessionAgreed.has(memberId)) return true
    const record = readRecord(memberId)
    return record !== null && record.version >= get().currentVersion()
  },

  requiresConsent: (memberId, isNewUser) => {
    if (get().sessionAgreed.has(memberId)) return false
    const record = readRecord(memberId)
    if (record) return record.version < get().currentVersion()
    return isNewUser
  },

  completeConsent: (memberId, marketingOptIn) => {
    writeRecord(memberId, {
      version: get().currentVersion(),
      agreedAt: new Date().toISOString(),
      marketingOptIn,
    })
    set((state) => ({
      revision: state.revision + 1,
      sessionAgreed: new Set(state.sessionAgreed).add(memberId),
    }))
  },

  marketingOptIn: (memberId) => readRecord(memberId)?.marketingOptIn ?? false,

  /** 설정 화면에서 마케팅 수신만 나중에 켜고 끌 수 있게 분리해 둔다. */
  setMarketingOptIn: (memberId, optIn) => {
    const record = readRecord(memberId)
    if (!record) return
    writeRecord(memberId, { ...record, marketingOptIn: optIn })
    set((state) => ({ revision: state.revision + 1 }))
  },

  clear: (memberId) => {
    try {
      localStorage.removeItem(storageKey(memberId))
    } catch {
      /* 무시 */
    }
    set((state) => {
      const next = new Set(state.sessionAgreed)
      next.delete(memberId)
      return { revision: state.revision + 1, sessionAgreed: next }
    })
  },
}))

import { create } from 'zustand'
import { consentApi, type ConsentResponse, type MemberConsent } from '../api/consentApi'

/**
 * 약관 동의 기록 — iOS `ConsentStore.swift` 대응.
 *
 * 서버가 동의 상태와 변경 이력의 원본이다. localStorage 기록은 서버에 닿지 못한
 * 부트스트랩 순간의 화면 깜빡임과 오프라인 폴백만 담당한다.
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
  agreedAt: string | null
  marketingOptIn: boolean
  /** false 는 '아직 필수 동의 없음' 표시. 이전 기록에는 키가 없고, 그건 동의한 기록이다. */
  requiredTermsAgreed?: boolean
}

/**
 * 동의가 아직 없다는 사실을 기록한다. 이미 필수 동의 기록이 있으면 건드리지 않는다.
 *
 * 기록을 지우기만 하면 서버가 닿지 않을 때의 폴백이 `isNewUser` 하나에 기대는데, 그 값은
 * 프로필 저장(applyProfile)과 토큰 회전에서 false 로 바뀐다. 그러면 로그인 때 동의 조회가
 * 한 번 실패한 신규 가입자가 프로필만 입력하고 동의 없이 앱에 들어간다.
 */
function writePending(memberId: number) {
  const existing = readRecord(memberId)
  if (existing && existing.requiredTermsAgreed !== false) return
  writeRecord(memberId, { version: 0, agreedAt: null, marketingOptIn: false, requiredTermsAgreed: false })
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

function removeRecord(memberId: number) {
  try {
    localStorage.removeItem(storageKey(memberId))
  } catch {
    /* 메모리의 서버 응답이 이번 세션 동안 우선된다 */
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
  /** 서버 조회를 마친 회원. 실패해도 로컬 폴백으로 진행할 수 있게 완료로 친다. */
  hydratedMemberIds: Set<number>
  /** null은 서버에도 기록이 없음, undefined는 아직 조회 전. */
  serverRecords: Record<number, MemberConsent | null | undefined>

  /** 재동의 기준 버전 = max(1, 서버값). */
  currentVersion: () => number
  updateServerConsentVersion: (version: number) => void
  hydrate: (memberId: number) => Promise<void>
  /** 신규 가입 직후 호출. 동의 전 상태를 기기에 남겨 서버 조회 실패 때의 폴백 근거로 쓴다. */
  markPending: (memberId: number) => void
  isHydrated: (memberId: number) => boolean
  /** 필수 약관에 현재 버전으로 동의했는가. */
  hasAgreedRequiredTerms: (memberId: number) => boolean
  /**
   * 동의 화면을 띄워야 하는가(iOS AuthManager.requiresTermsConsent).
   * 서버 조회 성공 후 기록이 없으면 기존 회원도 다시 받는다. 그래야 동의 시각·버전·출처를
   * 운영 서버에서 증빙할 수 있다. 조회 실패 때만 로컬 기록과 isNewUser를 폴백으로 쓴다.
   */
  requiresConsent: (memberId: number, isNewUser: boolean) => boolean
  completeConsent: (memberId: number, marketingOptIn: boolean) => Promise<boolean>
  marketingOptIn: (memberId: number) => boolean
  setMarketingOptIn: (memberId: number, optIn: boolean) => Promise<boolean>
  /** 회원 탈퇴 시 호출. 같은 기기에서 재가입하면 새로 동의받아야 한다. */
  clear: (memberId: number) => void
}

const hydrationRequests = new Map<number, Promise<void>>()

function cacheServerResponse(memberId: number, response: ConsentResponse) {
  const version = Math.max(1, response.current_version)
  try {
    localStorage.setItem(SERVER_VERSION_KEY, String(version))
  } catch {
    /* 메모리 상태는 아래에서 갱신한다 */
  }

  const record = response.consent
  // 필수 약관 동의가 있는 서버 기록만 기존 로컬 포맷으로 캐시한다. 마케팅만 동의한
  // 레거시 회원을 필수 약관 동의자로 오인하면 안 된다.
  if (record?.terms_version && record.required_terms_agreed_at) {
    writeRecord(memberId, {
      version: record.terms_version,
      agreedAt: record.required_terms_agreed_at,
      marketingOptIn: record.marketing_opt_in,
    })
  } else {
    // 서버가 원본이다. 서버에 필수 동의 증빙이 없으면 기기의 오래된 값으로
    // 통과시키지 말고 다음 게이트에서 다시 동의를 받는다. 지우지 않고 '미동의'로 남겨야
    // 다음 실행에서 조회가 실패해도 폴백이 통과시키지 않는다.
    removeRecord(memberId)
    writePending(memberId)
  }
  return { version, record }
}

export const useConsentStore = create<ConsentState>((set, get) => ({
  revision: 0,
  sessionAgreed: new Set<number>(),
  serverVersion: readServerVersion(),
  hydratedMemberIds: new Set<number>(),
  serverRecords: {},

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

  hydrate: async (memberId) => {
    if (get().hydratedMemberIds.has(memberId)) return
    const pending = hydrationRequests.get(memberId)
    if (pending) return pending

    const request = (async () => {
      try {
        const response = await consentApi.get()
        const cached = cacheServerResponse(memberId, response)
        set((state) => ({
          serverVersion: cached.version,
          serverRecords: { ...state.serverRecords, [memberId]: cached.record },
          hydratedMemberIds: new Set(state.hydratedMemberIds).add(memberId),
          revision: state.revision + 1,
        }))
      } catch {
        // 네트워크 장애가 앱 전체 진입을 막지는 않는다. 이번 실행은 로컬 기록과
        // is_new_user를 사용하고, 설정에서 저장할 때는 다시 서버를 호출한다.
        set((state) => ({
          hydratedMemberIds: new Set(state.hydratedMemberIds).add(memberId),
          revision: state.revision + 1,
        }))
      } finally {
        hydrationRequests.delete(memberId)
      }
    })()
    hydrationRequests.set(memberId, request)
    return request
  },

  markPending: (memberId) => writePending(memberId),

  isHydrated: (memberId) => get().hydratedMemberIds.has(memberId),

  hasAgreedRequiredTerms: (memberId) => {
    if (get().sessionAgreed.has(memberId)) return true
    const server = get().serverRecords[memberId]
    if (server !== undefined) {
      return Boolean(
        server?.required_terms_agreed_at &&
          server.terms_version !== null &&
          server.terms_version >= get().currentVersion(),
      )
    }
    const record = readRecord(memberId)
    return record !== null && record.requiredTermsAgreed !== false && record.version >= get().currentVersion()
  },

  requiresConsent: (memberId, isNewUser) => {
    if (get().sessionAgreed.has(memberId)) return false
    const server = get().serverRecords[memberId]
    if (server !== undefined) {
      if (server?.required_terms_agreed_at && server.terms_version !== null) {
        return server.terms_version < get().currentVersion()
      }
      return true
    }
    const record = readRecord(memberId)
    if (record) return record.requiredTermsAgreed === false || record.version < get().currentVersion()
    return isNewUser
  },

  completeConsent: async (memberId, marketingOptIn) => {
    try {
      const response = await consentApi.accept(get().currentVersion(), marketingOptIn)
      const cached = cacheServerResponse(memberId, response)
      set((state) => ({
        serverVersion: cached.version,
        serverRecords: { ...state.serverRecords, [memberId]: cached.record },
        hydratedMemberIds: new Set(state.hydratedMemberIds).add(memberId),
        revision: state.revision + 1,
        sessionAgreed: new Set(state.sessionAgreed).add(memberId),
      }))
      return true
    } catch {
      return false
    }
  },

  marketingOptIn: (memberId) => {
    const server = get().serverRecords[memberId]
    if (server !== undefined) return server?.marketing_opt_in ?? false
    return readRecord(memberId)?.marketingOptIn ?? false
  },

  /** 설정 화면에서 마케팅 수신만 나중에 켜고 끌 수 있게 분리해 둔다. */
  setMarketingOptIn: async (memberId, optIn) => {
    try {
      const response = await consentApi.updateMarketing(optIn)
      const cached = cacheServerResponse(memberId, response)
      set((state) => ({
        serverVersion: cached.version,
        serverRecords: { ...state.serverRecords, [memberId]: cached.record },
        hydratedMemberIds: new Set(state.hydratedMemberIds).add(memberId),
        revision: state.revision + 1,
      }))
      return true
    } catch {
      return false
    }
  },

  clear: (memberId) => {
    removeRecord(memberId)
    set((state) => {
      const next = new Set(state.sessionAgreed)
      next.delete(memberId)
      const hydrated = new Set(state.hydratedMemberIds)
      hydrated.delete(memberId)
      const serverRecords = { ...state.serverRecords }
      delete serverRecords[memberId]
      return {
        revision: state.revision + 1,
        sessionAgreed: next,
        hydratedMemberIds: hydrated,
        serverRecords,
      }
    })
  },
}))

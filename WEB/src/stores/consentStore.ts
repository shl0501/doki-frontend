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
 * zustand 로 감싼 이유는 AuthGate 가 동의 완료 순간 다시 그려져야 해서다 —
 * localStorage 쓰기만으로는 React 에 신호가 없다.
 */

/** 약관 문구가 바뀌어 재동의가 필요해지면 이 값을 올린다. */
export const CONSENT_CURRENT_VERSION = 1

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

interface ConsentState {
  /** 기록이 바뀔 때마다 올라간다. 구독자는 이걸 물어 다시 계산한다. */
  revision: number
  /** 이번 세션에서 동의를 마친 계정(저장 실패 대비 메모리 폴백). */
  sessionAgreed: Set<number>

  hasAgreedRequiredTerms: (memberId: number) => boolean
  completeConsent: (memberId: number, marketingOptIn: boolean) => void
  marketingOptIn: (memberId: number) => boolean
  setMarketingOptIn: (memberId: number, optIn: boolean) => void
  /** 회원 탈퇴 시 호출. 같은 기기에서 재가입하면 새로 동의받아야 한다. */
  clear: (memberId: number) => void
}

export const useConsentStore = create<ConsentState>((set, get) => ({
  revision: 0,
  sessionAgreed: new Set<number>(),

  hasAgreedRequiredTerms: (memberId) => {
    if (get().sessionAgreed.has(memberId)) return true
    const record = readRecord(memberId)
    return record !== null && record.version >= CONSENT_CURRENT_VERSION
  },

  completeConsent: (memberId, marketingOptIn) => {
    writeRecord(memberId, {
      version: CONSENT_CURRENT_VERSION,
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

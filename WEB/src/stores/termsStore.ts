import { create } from 'zustand'
import { termsApi } from '../api/termsApi'
import { TERMS_DOCUMENTS, TERMS_DOC_KEY_MAP, type TermsDocumentId } from '../domain/termsDocuments'
import { useConsentStore } from './consentStore'

/**
 * 서버에서 받은 약관 본문 캐시 — iOS `TermsCache` 대응. 화면들은 이쪽을 보고, 없으면 번들로 떨어진다.
 *
 * 받아 온 본문은 localStorage 에도 남겨서 다음 실행에서 오프라인이어도 마지막으로 게시된 약관을
 * 보여 준다. 성공하면 재동의 판단에 쓰는 `consent_version` 도 consentStore 에 넘긴다.
 */

const BODIES_KEY = 'dokilabs.terms.bodies'

type Bodies = Partial<Record<TermsDocumentId, string>>

function readBodies(): Bodies {
  try {
    const raw = window.localStorage.getItem(BODIES_KEY)
    if (!raw) return {}
    const parsed = JSON.parse(raw) as Record<string, unknown>
    const out: Bodies = {}
    for (const id of Object.keys(TERMS_DOCUMENTS) as TermsDocumentId[]) {
      const value = parsed[id]
      if (typeof value === 'string' && value.length > 0) out[id] = value
    }
    return out
  } catch {
    return {}
  }
}

interface TermsState {
  bodies: Bodies
  requiredDocumentsReady: boolean
  /** 캐시 → 번들 순 폴백. */
  body: (id: TermsDocumentId) => string
  /** 서버 약관을 받아 캐시를 갱신한다. 실패해도 조용히 둔다 — 폴백이 있으므로 화면이 비지 않는다. */
  refresh: () => Promise<void>
}

const initialBodies = readBodies()

export const useTermsStore = create<TermsState>((set, get) => ({
  bodies: initialBodies,
  requiredDocumentsReady: Boolean(initialBodies.termsOfService && initialBodies.privacyConsent),

  body: (id) => get().bodies[id] ?? TERMS_DOCUMENTS[id].body,

  refresh: async () => {
    let response
    try {
      response = await termsApi.fetch()
    } catch {
      return
    }
    if (!response || !Array.isArray(response.documents)) return
    const updated: Bodies = {}
    for (const document of response.documents) {
      const id = TERMS_DOC_KEY_MAP[document.doc_key]
      if (!id || typeof document.body !== 'string') continue
      updated[id] = document.body
    }
    try {
      window.localStorage.setItem(BODIES_KEY, JSON.stringify(updated))
    } catch {
      /* 프라이빗 모드 */
    }
    set({
      bodies: updated,
      requiredDocumentsReady: Boolean(updated.termsOfService && updated.privacyConsent),
    })
    if (typeof response.consent_version === 'number') {
      useConsentStore.getState().updateServerConsentVersion(response.consent_version)
    }
  },
}))

/** 렌더에서 본문을 구독할 때. */
export function useTermsBody(id: TermsDocumentId): string {
  return useTermsStore((state) => state.bodies[id] ?? TERMS_DOCUMENTS[id].body)
}

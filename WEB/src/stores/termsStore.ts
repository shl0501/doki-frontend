import { create } from 'zustand'
import { termsApi } from '../api/termsApi'
import { TERMS_DOCUMENTS, TERMS_DOC_KEY_MAP, type TermsDocumentId } from '../domain/termsDocuments'
import { getLocale } from '../i18n/locale'
import { useConsentStore } from './consentStore'

/**
 * 서버에서 받은 약관 본문 캐시 — iOS `TermsCache` 대응. 화면들은 이쪽을 보고, 없으면 번들로 떨어진다.
 *
 * 받아 온 본문은 localStorage 에도 남겨서 다음 실행에서 오프라인이어도 마지막으로 게시된 약관을
 * 보여 준다. 성공하면 재동의 판단에 쓰는 `consent_version` 도 consentStore 에 넘긴다.
 */

const bodiesKey = (locale: string) => `dokilabs.terms.bodies.${locale}`

type Bodies = Partial<Record<TermsDocumentId, string>>

function readBodies(): Bodies {
  try {
    const raw = window.localStorage.getItem(bodiesKey(getLocale()))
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
  /**
   * 서버 약관을 받아 캐시를 갱신한다. 실패해도 던지지 않는다 — 폴백이 있으므로 화면이 비지 않는다.
   * 성공 여부를 돌려준다: 동의 화면이 재시도를 판단할 근거다(iOS 035e54b).
   */
  refresh: () => Promise<boolean>
}

const initialBodies = readBodies()

/** 진행 중인 조회. RootGate 의 첫 조회와 동의 화면의 조회가 겹치면 한 요청을 같이 기다린다. */
let inFlight: Promise<boolean> | null = null

export const useTermsStore = create<TermsState>((set, get) => ({
  bodies: initialBodies,
  requiredDocumentsReady: Boolean(initialBodies.termsOfService && initialBodies.privacyConsent),

  body: (id) => get().bodies[id] ?? TERMS_DOCUMENTS[id].body,

  refresh: () => {
    if (inFlight) return inFlight
    inFlight = refreshOnce(set).finally(() => {
      inFlight = null
    })
    return inFlight
  },
}))

type SetTerms = (partial: Partial<Pick<TermsState, 'bodies' | 'requiredDocumentsReady'>>) => void

async function refreshOnce(set: SetTerms): Promise<boolean> {
  let response
  try {
    response = await termsApi.fetch(getLocale())
  } catch {
    return false
  }
  if (!response || !Array.isArray(response.documents)) return false
  const updated: Bodies = {}
  // 구형 통합 문서를 먼저 폴백으로 채운다.
  const legacy = response.documents.find((document) => document.doc_key === 'privacy')
  if (legacy && typeof legacy.body === 'string') {
    updated.privacyPolicy = legacy.body
    updated.privacyConsent = legacy.body
  }
  for (const document of response.documents) {
    if (document.doc_key === 'privacy') continue
    const ids = TERMS_DOC_KEY_MAP[document.doc_key]
    if (!ids || typeof document.body !== 'string') continue
    for (const id of ids) {
      // 새 분리 문서가 게시되면 응답 순서와 관계없이 구형 폴백보다 우선한다.
      updated[id] = document.body
    }
  }
  try {
    window.localStorage.setItem(bodiesKey(response.locale || getLocale()), JSON.stringify(updated))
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
  return true
}

/** 렌더에서 본문을 구독할 때. */
export function useTermsBody(id: TermsDocumentId): string {
  return useTermsStore((state) => state.bodies[id] ?? TERMS_DOCUMENTS[id].body)
}

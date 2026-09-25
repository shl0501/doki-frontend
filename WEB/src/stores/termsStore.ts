import { create } from 'zustand'
import { termsApi } from '../api/termsApi'
import { TERMS_DOCUMENTS, TERMS_DOC_KEY_MAP, termsUnavailableBody, type TermsDocumentId } from '../domain/termsDocuments'
import { getLocale, type AppLocale } from '../i18n/locale'
import { useConsentStore } from './consentStore'

/**
 * 서버에서 받은 약관 본문 캐시 — iOS `TermsCache` 대응. 화면들은 이쪽을 보고, 없으면 번들로 떨어진다.
 *
 * 받아 온 본문은 localStorage 에도 남겨서 다음 실행에서 오프라인이어도 마지막으로 게시된 약관을
 * 보여 준다. 성공하면 재동의 판단에 쓰는 `consent_version` 도 consentStore 에 넘긴다.
 */

const bodiesKey = (locale: string) => `dokilabs.terms.bodies.${locale}`

type Bodies = Partial<Record<TermsDocumentId, string>>

function readBodies(locale: AppLocale): Bodies {
  try {
    const raw = window.localStorage.getItem(bodiesKey(locale))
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
  locale: AppLocale
  bodies: Bodies
  requiredDocumentsReady: boolean
  /** 캐시 → 번들 순 폴백. */
  body: (id: TermsDocumentId) => string
  /**
   * 서버 약관을 받아 캐시를 갱신한다. 실패해도 던지지 않는다 — 폴백이 있으므로 화면이 비지 않는다.
   * 성공 여부를 돌려준다: 동의 화면이 재시도를 판단할 근거다(iOS 035e54b).
   */
  refresh: (locale?: AppLocale) => Promise<boolean>
  /** UI 언어가 바뀌면 이전 언어 본문을 즉시 버리고 같은 언어 캐시로 전환한다. */
  activateLocale: (locale: AppLocale) => void
}

const initialLocale = getLocale()
const initialBodies = readBodies(initialLocale)

/** 언어별 진행 중인 조회. 언어 전환 전후 요청이 서로의 응답을 가로채지 않는다. */
const inFlight = new Map<AppLocale, Promise<boolean>>()

export const useTermsStore = create<TermsState>((set, get) => ({
  locale: initialLocale,
  bodies: initialBodies,
  requiredDocumentsReady: Boolean(initialBodies.termsOfService && initialBodies.privacyConsent),

  body: (id) => get().bodies[id] ?? termsUnavailableBody(id, get().locale),

  refresh: (requestedLocale = get().locale) => {
    const pending = inFlight.get(requestedLocale)
    if (pending) return pending
    const request = refreshOnce(set, get, requestedLocale).finally(() => {
      inFlight.delete(requestedLocale)
    })
    inFlight.set(requestedLocale, request)
    return request
  },

  activateLocale: (locale) => {
    if (locale === get().locale) return
    const bodies = readBodies(locale)
    set({
      locale,
      bodies,
      requiredDocumentsReady: Boolean(bodies.termsOfService && bodies.privacyConsent),
    })
  },
}))

type SetTerms = (partial: Partial<Pick<TermsState, 'bodies' | 'requiredDocumentsReady'>>) => void
type GetTerms = () => TermsState

async function refreshOnce(set: SetTerms, get: GetTerms, requestedLocale: AppLocale): Promise<boolean> {
  let response
  try {
    response = await termsApi.fetch(requestedLocale)
  } catch {
    return false
  }
  if (!response || !Array.isArray(response.documents)) return false
  // 서버의 한국어 폴백을 선택 언어 문서로 오인해 저장하거나 동의받지 않는다.
  if (response.locale !== requestedLocale) return false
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
    window.localStorage.setItem(bodiesKey(requestedLocale), JSON.stringify(updated))
  } catch {
    /* 프라이빗 모드 */
  }
  // 언어를 바꾸는 동안 이전 요청이 늦게 끝나도 현재 화면을 덮어쓰지 않는다.
  if (get().locale === requestedLocale) {
    set({
      bodies: updated,
      requiredDocumentsReady: Boolean(updated.termsOfService && updated.privacyConsent),
    })
  }
  if (typeof response.consent_version === 'number') {
    useConsentStore.getState().updateServerConsentVersion(response.consent_version)
  }
  return Boolean(updated.termsOfService && updated.privacyConsent)
}

/** 렌더에서 본문을 구독할 때. */
export function useTermsBody(id: TermsDocumentId): string {
  return useTermsStore((state) => state.bodies[id] ?? termsUnavailableBody(id, state.locale))
}

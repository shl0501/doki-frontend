import { apiFetch, isAbortError } from './client'
import type { MemberMe, MemberPreferencesUpdate, MemberProfileUpdate } from './types'
import { contentLocaleFor, isAppLocale, type ContentLocale } from '../i18n/contentLocale'
import { getLocale, type AppLocale } from '../i18n/locale'
import { tokenStore } from './tokenStore'
import { guestSession } from './guestSession'

type Selection = { contentLocale: ContentLocale; preferredLocale?: AppLocale }
type PreferenceContext = {
  owner: string | null
  controller: AbortController
  intent: number
  queue: Promise<unknown>
  desired?: Selection
  restoration?: { intent: number; locale: AppLocale; promise: Promise<AppLocale> }
}
let preferenceContext: PreferenceContext | undefined

function ownerKey(): string | null {
  const owner = tokenStore.member?.id ?? tokenStore.accessToken
  return owner == null ? null : `${owner}:${tokenStore.isGuest}`
}

function contextForAccount(): PreferenceContext {
  const owner = ownerKey()
  if (preferenceContext?.owner === null) preferenceContext.owner = owner
  if (preferenceContext && preferenceContext.owner !== owner) resetPreferences()
  return preferenceContext ??= { owner, controller: new AbortController(), intent: 0, queue: Promise.resolve() }
}

function resetPreferences(): void {
  preferenceContext?.controller.abort()
  preferenceContext = undefined
}

function checkOwner(context: PreferenceContext, signal: AbortSignal): void {
  if (contextForAccount() !== context) throw new DOMException('Account changed', 'AbortError')
  signal.throwIfAborted()
}

async function withSignal<T>(context: PreferenceContext, external: AbortSignal | undefined, work: (signal: AbortSignal) => Promise<T>): Promise<T> {
  const controller = new AbortController()
  const abort = () => controller.abort()
  context.controller.signal.addEventListener('abort', abort)
  external?.addEventListener('abort', abort)
  if (context.controller.signal.aborted || external?.aborted) abort()
  try {
    await guestSession.ensure()
    checkOwner(context, controller.signal)
    return await work(controller.signal)
  } finally {
    context.controller.signal.removeEventListener('abort', abort)
    external?.removeEventListener('abort', abort)
  }
}

// 두 PATCH가 다른 언어 저장과 섞이지 않도록 한 저장을 끝낸 뒤 다음 저장을 시작한다.
function queuePreferenceWrite<T>(context: PreferenceContext, write: () => Promise<T>): Promise<T> {
  const next = context.queue.then(write)
  context.queue = next.catch(() => undefined)
  return next
}

function persistContentLocale(context: PreferenceContext, content_locale: ContentLocale, signal: AbortSignal) {
  checkOwner(context, signal)
  return apiFetch<{ content_locale: ContentLocale }>('/api/v1/members/me/preferences', {
    method: 'PATCH', body: { content_locale }, auth: 'required', signal,
    assertSession: () => checkOwner(context, signal),
  })
}

async function persistPreferences(context: PreferenceContext, body: MemberPreferencesUpdate, signal: AbortSignal) {
  await persistContentLocale(context, contentLocaleFor(body.preferred_locale), signal)
  checkOwner(context, signal)
  return apiFetch<{ preferred_locale: AppLocale }>('/api/v1/members/me/preferences', {
    method: 'PATCH', body, auth: 'required', signal,
    assertSession: () => checkOwner(context, signal),
  })
}

function saveSelection(context: PreferenceContext, selection: Selection, signal?: AbortSignal) {
  context.intent += 1
  context.desired = selection
  return queuePreferenceWrite(context, () => withSignal(context, signal, async ownedSignal => {
    const result = selection.preferredLocale
      ? await persistPreferences(context, { preferred_locale: selection.preferredLocale }, ownedSignal)
      : await persistContentLocale(context, selection.contentLocale, ownedSignal)
    if (context.desired === selection) context.desired = undefined
    return result
  }).catch(error => {
    if (isAbortError(error) && context.desired === selection) context.desired = undefined
    throw error
  }))
}

/** iOS `MemberAPI.swift` 대응. 크레딧 잔액의 유일한 출처다(별도 credits API 는 안 쓴다). */
export const memberApi = {
  /** GET /api/v1/members/me/attendance — MY 탭 출석 카드 상태(2026-10-21). 해석은 `domain/attendance`. */
  attendance: (signal?: AbortSignal) =>
    apiFetch<unknown>('/api/v1/members/me/attendance', { auth: 'required', cache: 'no-store', signal }),

  /**
   * POST /api/v1/members/me/attendance — 오늘 출석하고 보상을 받는다. 같은 날 두 번째는 200 already=true.
   * 꺼져 있으면 403 ATTENDANCE_DISABLED, 게스트는 403 GUEST_NOT_ALLOWED.
   */
  attend: () =>
    apiFetch<unknown>('/api/v1/members/me/attendance', { method: 'POST', body: {}, auth: 'required' }),

  /** GET /api/v1/members/me/feedback — 스테이지 클리어 뒤 앱 안 피드백을 물을지(2026-10-23). 해석은 `domain/feedback`. */
  feedbackStatus: (signal?: AbortSignal) =>
    apiFetch<unknown>('/api/v1/members/me/feedback', { auth: 'required', cache: 'no-store', signal }),

  /**
   * POST /api/v1/members/me/feedback — 앱 안 피드백(별점 1~5·한 줄 의견). 처음 한 번만 보상, 두 번째는
   * already=true. 스토어 리뷰와 무관하다. 꺼져 있으면 403 FEEDBACK_DISABLED.
   */
  sendFeedback: (body: { rating: number; comment: string | null; platform: 'web'; locale: string }) =>
    apiFetch<unknown>('/api/v1/members/me/feedback', { method: 'POST', body, auth: 'required' }),

  /** POST /api/v1/members/me/feedback/dismiss — 피드백 창을 그냥 닫았다. 서버가 며칠 뒤·최대 세 번까지만 다시 묻는다. */
  dismissFeedback: () => apiFetch<unknown>('/api/v1/members/me/feedback/dismiss', { method: 'POST', auth: 'required' }),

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

  // 서버 계약은 한 요청에 한 언어 필드만 받는다. 콘텐츠 저장이 성공한 뒤 UI 선호를 기록한다.
  updatePreferences: (body: MemberPreferencesUpdate, signal?: AbortSignal) => {
    return saveSelection(contextForAccount(), { contentLocale: contentLocaleFor(body.preferred_locale), preferredLocale: body.preferred_locale }, signal)
  },

  updateContentLocale: (content_locale: ContentLocale, signal?: AbortSignal) => {
    return saveSelection(contextForAccount(), { contentLocale: content_locale }, signal)
  },

  resetPreferences,

  /** 게스트도 실제 계정을 갖는다. 화면 선호는 기기에 두고 대화 언어를 계정에 저장한다. */
  syncGuestPreferences: (locale: AppLocale, signal?: AbortSignal) =>
    memberApi.updateContentLocale(contentLocaleFor(locale), signal),

  waitForPreferences: async (): Promise<void> => {
    const context = contextForAccount()
    // 자식 통화 effect는 App의 복원 effect보다 먼저 실행될 수 있다.
    if (!context.restoration && context.intent === 0) memberApi.syncPreferences(getLocale())
    const restoration = context.restoration
    if (restoration && restoration.intent === context.intent) {
      try {
        await restoration.promise
      } catch (error) {
        if (!isAbortError(error) && restoration.intent === context.intent) {
          await memberApi.syncPreferences(restoration.locale)
        }
      }
    }
    for (;;) {
      let pending: Promise<unknown>
      do {
        pending = context.queue
        await pending
      } while (pending !== context.queue)
      checkOwner(context, context.controller.signal)
      if (!context.desired) return
      await saveSelection(context, context.desired)
    }
  },

  /** 로그인·복원 때 서버 UI 선호를 적용하고, 이전 클라이언트가 빠뜨린 콘텐츠 언어를 맞춘다. */
  syncPreferences: (currentLocale: AppLocale, signal?: AbortSignal): Promise<AppLocale> => {
    const context = contextForAccount()
    const intent = context.intent
    const localLocale = getLocale()
    const stale = () => contextForAccount() !== context || intent !== context.intent || getLocale() !== localLocale || signal?.aborted
    const promise = withSignal(context, signal, async ownedSignal => {
      const me = await memberApi.me(ownedSignal)
      if (stale()) return getLocale()
      const locale = isAppLocale(me.preferred_locale) ? me.preferred_locale : currentLocale
      if (!isAppLocale(me.preferred_locale) || me.content_locale !== contentLocaleFor(locale)) {
        return queuePreferenceWrite(context, async () => {
          if (stale()) return getLocale()
          if (!isAppLocale(me.preferred_locale)) {
            await persistPreferences(context, { preferred_locale: locale }, ownedSignal)
          } else {
            await persistContentLocale(context, contentLocaleFor(locale), ownedSignal)
          }
          return stale() ? getLocale() : locale
        })
      }
      return locale
    })
    context.restoration = { intent, locale: currentLocale, promise }
    return promise
  },

  /** DELETE /api/v1/members/me — 회원 탈퇴. 서버 삭제가 성공해야 로컬 로그아웃한다. */
  deleteMe: (signal?: AbortSignal) =>
    apiFetch<void>('/api/v1/members/me', { method: 'DELETE', auth: 'required', signal }),
}

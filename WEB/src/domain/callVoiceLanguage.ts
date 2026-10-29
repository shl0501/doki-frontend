import type { AppLocale } from '../i18n/locale.ts'

/**
 * 통화 언어에 목소리가 없을 때(2026-10-20, Android b2b2e51 과 같은 규칙).
 *
 * 통화를 걸기 직전에 계정 대화 언어를 화면 언어로 맞추는데, 캐릭터에게 그 언어 목소리가 없으면
 * 서버가 409 `{"detail":{"code":"VOICE_LANGUAGE_NOT_AVAILABLE","locale":"hi","available":["ko"]}}`
 * 로 통화를 열지 않는다. 다시 시도해도 같다 — 목소리가 있는 언어로 바꿔야 열린다.
 *
 * `ApiError` 를 직접 들이지 않고 모양(status·code·payload)만 본다 — 도메인 테스트가 가볍게.
 */

export const VOICE_LANGUAGE_NOT_AVAILABLE = 'VOICE_LANGUAGE_NOT_AVAILABLE'

export interface VoiceLanguageUnavailable {
  /** 서버 콘텐츠 언어 코드(예: "hi"). 모르면 빈 문자열. */
  locale: string
  /** 이 캐릭터가 말할 수 있는 콘텐츠 언어 코드. */
  available: string[]
}

interface ErrorLike {
  status?: unknown
  code?: unknown
  payload?: unknown
}

/** 409 VOICE_LANGUAGE_NOT_AVAILABLE 면 그 내용을, 아니면 null. */
export function voiceLanguageUnavailableOf(error: unknown): VoiceLanguageUnavailable | null {
  if (!error || typeof error !== 'object') return null
  const { status, code, payload } = error as ErrorLike
  if (code !== VOICE_LANGUAGE_NOT_AVAILABLE) return null
  if (typeof status === 'number' && status !== 409) return null
  const detail = payload && typeof payload === 'object' ? (payload as Record<string, unknown>) : {}
  const available = Array.isArray(detail.available)
    ? detail.available.filter((item): item is string => typeof item === 'string' && item.trim().length > 0).map((item) => item.trim())
    : []
  return { locale: typeof detail.locale === 'string' ? detail.locale : '', available }
}

/**
 * 통화 화면에 들어가기 전에 막을지(2026-10-29). 프로필의 `call_locales` 에 지금 화면 언어의 콘텐츠
 * 코드가 없으면 서버가 통화 시작을 409 로 거절한다 — 연결을 시작하기 전에 같은 안내를 띄운다.
 * 목록이 없으면(구버전 서버·언어로 막지 않는 캐릭터) null.
 */
export function callLanguageBlockOf(
  callLocales: readonly string[] | null | undefined,
  locale: AppLocale,
): VoiceLanguageUnavailable | null {
  if (!Array.isArray(callLocales)) return null
  // 화면 언어 → 콘텐츠 코드는 앞 두 글자다(`contentLocaleFor` 와 같다 — 그 파일은 테스트에서 못 들인다).
  const wanted = locale.slice(0, 2).toLowerCase()
  const available = callLocales.filter((item): item is string => typeof item === 'string' && item.trim().length > 0).map((item) => item.trim())
  return available.includes(wanted) ? null : { locale: wanted, available }
}

/** 서버 콘텐츠 언어 코드 → (화면 언어, 그 언어로 쓴 이름). Android `CALL_LANGUAGE_UI` 와 같다. */
export const CALL_LANGUAGE_UI: Readonly<Record<string, { appLocale: AppLocale; name: string }>> = {
  ko: { appLocale: 'ko-KR', name: '한국어' },
  en: { appLocale: 'en-US', name: 'English' },
  ja: { appLocale: 'ja-JP', name: '日本語' },
  hi: { appLocale: 'hi-IN', name: 'हिन्दी' },
  es: { appLocale: 'es-ES', name: 'Español' },
}

/**
 * 바꿔 걸 언어. 한국어를 먼저 권한다(모든 캐릭터의 기본 언어). 없으면 화면이 아는 첫 언어.
 * 화면이 아는 언어가 하나도 없으면 null — 나가기만 남는다.
 */
export function callLanguageTarget(available: readonly string[]): { appLocale: AppLocale; name: string } | null {
  const codes = available.map((code) => code.toLowerCase().slice(0, 2))
  const code = codes.includes('ko') ? 'ko' : codes.find((item) => item in CALL_LANGUAGE_UI)
  return code ? CALL_LANGUAGE_UI[code] : null
}

import { korean } from './locale.ko.ts'
import { english } from './locale.en.ts'
import { japanese } from './locale.ja.ts'
import { hindi } from './locale.hi.ts'
import { spanish } from './locale.es.ts'
import { withParticle } from '../domain/korean.ts'

export type AppLocale = 'ko-KR' | 'en-US' | 'ja-JP' | 'hi-IN' | 'es-ES'

const KEY = 'dokilabs.locale'
const supported: AppLocale[] = ['ko-KR', 'en-US', 'ja-JP', 'hi-IN', 'es-ES']

export function detectLocale(): AppLocale {
  const saved = window.localStorage.getItem(KEY) as AppLocale | null
  if (saved && supported.includes(saved)) return saved
  const language = navigator.language.toLowerCase()
  if (language.startsWith('ko')) return 'ko-KR'
  if (language.startsWith('ja')) return 'ja-JP'
  if (language.startsWith('hi')) return 'hi-IN'
  if (language.startsWith('es')) return 'es-ES'
  return 'en-US'
}

export function setLocale(locale: AppLocale): void {
  window.localStorage.setItem(KEY, locale)
  document.documentElement.lang = locale.slice(0, 2)
  window.dispatchEvent(new CustomEvent('dokilabs:locale', { detail: locale }))
}

export function localeLabel(locale: AppLocale): string {
  if (locale === 'ko-KR') return '한국어'
  if (locale === 'ja-JP') return '日本語'
  if (locale === 'hi-IN') return 'हिन्दी'
  if (locale === 'es-ES') return 'Español'
  return 'English'
}

export function getLocale(): AppLocale {
  return detectLocale()
}

export type TranslationParams = Record<string, string | number>

/** `t` / `localized` 와 같은 꼴 — 훅 밖 모듈이 번역 함수를 인자로 받을 때. */
export type Translate = (key: string, params?: TranslationParams) => string

let missingKeyHandler: (key: string) => void = () => {}

/** 사전에 없는 키를 보고받을 곳. 개발 빌드에서 `main.tsx` 가 건다. */
export function setMissingKeyHandler(handler: (key: string) => void): void {
  missingKeyHandler = handler
}

function missing(key: string): string {
  missingKeyHandler(key)
  return key
}

/**
 * `{id}` 를 params 값으로, `{id|이|가}` 는 값의 마지막 받침을 보고 조사를 붙여 바꾼다.
 * params 에 없는 토큰은 그대로 남긴다(누락이 화면에 보이게).
 */
export function format(template: string, params?: TranslationParams): string {
  if (!params) return template
  return template.replace(/\{(\w+)(?:\|([^|}]*)\|([^|}]*))?\}/g, (token, id: string, withFinal?: string, withoutFinal?: string) => {
    if (!Object.hasOwn(params, id)) return token
    const value = String(params[id])
    return withFinal === undefined || withoutFinal === undefined ? value : withParticle(value, withFinal, withoutFinal)
  })
}

/** 의미 키 꼴 — `area.item` 또는 `area.group.item`, lowerCamel(설계서 규칙 1). */
export const SEMANTIC_KEY = /^[a-z][a-zA-Z0-9]*(\.[a-z][a-zA-Z0-9]*){1,2}$/

const DICTIONARIES: Record<AppLocale, Record<string, string>> = {
  'ko-KR': korean,
  'en-US': english,
  'ja-JP': japanese,
  'hi-IN': hindi,
  'es-ES': spanish,
}

/** 사전 조회 — 다른 언어로 폴백하지 않는다. 없으면 키를 그대로 돌려주고 보고한다(설계서 규칙 3). */
function lookup(locale: AppLocale, key: string): string {
  return DICTIONARIES[locale][key] ?? missing(key)
}

/**
 * 상태 하나가 키와 표시 글을 함께 담을 때 쓰는 규칙: **모듈이 정한 문구는 키로, 서버·`Error` 에서 온 문장은
 * 표시 글 그대로** 둔다. 화면은 이 함수로 키만 번역하고 나머지는 손대지 않는다(서버 문장은 번역 대상이 아니다).
 */
export function displayText(t: Translate, text: string): string {
  return SEMANTIC_KEY.test(text) ? t(text) : text
}

export function translate(locale: AppLocale, key: string, params?: TranslationParams): string {
  return format(lookup(locale, key), params)
}

import type { AppLocale } from './locale'

export type ContentLocale = 'ko' | 'en' | 'ja' | 'hi' | 'es'

const contentLocales: Record<AppLocale, ContentLocale> = {
  'ko-KR': 'ko',
  'en-US': 'en',
  'ja-JP': 'ja',
  'hi-IN': 'hi',
  'es-ES': 'es',
}

export function isAppLocale(value: unknown): value is AppLocale {
  return typeof value === 'string' && Object.hasOwn(contentLocales, value)
}

export function contentLocaleFor(locale: AppLocale): ContentLocale {
  return contentLocales[locale]
}

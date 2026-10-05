import { createContext, useCallback, useContext, useEffect, useMemo, useState } from 'react'
import { getLocale, setLocale as persistLocale, translate, type AppLocale } from './locale'

interface LocaleContextValue {
  locale: AppLocale
  setLocale: (locale: AppLocale) => void
  t: (key: string) => string
}

const LocaleContext = createContext<LocaleContextValue | null>(null)

export function LocaleProvider({ children }: { children: React.ReactNode }) {
  const [locale, setCurrentLocale] = useState<AppLocale>(() => getLocale())

  const setLocale = useCallback((next: AppLocale) => {
    persistLocale(next)
    setCurrentLocale(next)
  }, [])

  useEffect(() => {
    document.title = `PING - ${translate(locale, 'AI 영상통화')}`
    document.documentElement.lang = locale.slice(0, 2)
    document.documentElement.dataset.locale = locale
  }, [locale])

  const value = useMemo<LocaleContextValue>(() => ({
    locale,
    setLocale,
    t: (key) => translate(locale, key),
  }), [locale, setLocale])

  return <LocaleContext.Provider value={value}>{children}</LocaleContext.Provider>
}

export function useLocale(): LocaleContextValue {
  const value = useContext(LocaleContext)
  if (!value) throw new Error('useLocale must be used inside LocaleProvider')
  return value
}

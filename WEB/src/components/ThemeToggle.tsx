import { useEffect, useState } from 'react'
import { getTheme, setTheme, subscribeTheme, type AppThemeName } from '../theme/theme'
import { Icon } from './Icon'
import { useLocale } from '../i18n/LocaleProvider'
import './ThemeToggle.css'

export function ThemeToggle({ className = '' }: { className?: string }) {
  const { t } = useLocale()
  const [theme, setCurrentTheme] = useState<AppThemeName>(getTheme)

  useEffect(() => subscribeTheme(setCurrentTheme), [])

  const isDark = theme === 'dark'
  const nextTheme: AppThemeName = isDark ? 'light' : 'dark'

  return (
    <button
      type="button"
      className={`theme-toggle${className ? ` ${className}` : ''}`}
      aria-label={t(isDark ? 'settings.theme.toLightAria' : 'settings.theme.toDarkAria')}
      aria-pressed={isDark}
      onClick={() => setTheme(nextTheme)}
    >
      <span className="theme-toggle__label">{t(isDark ? 'settings.theme.dark' : 'settings.theme.light')}</span>
      <span className="theme-toggle__switch" aria-hidden="true">
        <span className="theme-toggle__knob">
          <Icon name={isDark ? 'dark_mode' : 'light_mode'} size={14} filled />
        </span>
      </span>
    </button>
  )
}

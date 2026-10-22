import { useEffect, useId, useRef, useState } from 'react'
import { createPortal } from 'react-dom'
import { useLocation, useNavigate } from 'react-router-dom'
import { useAuthStore } from '../stores/authStore'
import { locationPath } from '../domain/navigation'
import { Icon } from './Icon'
import { ThemeToggle } from './ThemeToggle'
import { APP_NAVIGATION_ITEMS, isNavigationItemActive } from './appNavigation'
import './MobileNavigationDrawer.css'
import { useLocale } from '../i18n/LocaleProvider'

interface MobileNavigationDrawerProps {
  onNavigate?: (path: string) => void
  className?: string
  disabled?: boolean
}

/** 1024px 미만 웹에서 하단 탭 대신 쓰는 왼쪽 슬라이드 메뉴. */
export function MobileNavigationDrawer({
  onNavigate,
  className = '',
  disabled = false,
}: MobileNavigationDrawerProps) {
  const routerNavigate = useNavigate()
  const location = useLocation()
  const { pathname } = location
  const panelId = useId()
  const closeButtonRef = useRef<HTMLButtonElement>(null)
  const [open, setOpen] = useState(false)
  const status = useAuthStore((state) => state.status)
  const member = useAuthStore((state) => state.member)
  const signOut = useAuthStore((state) => state.signOut)
  const navigate = onNavigate ?? routerNavigate
  const { t } = useLocale()

  useEffect(() => {
    if (!open) return
    const previousOverflow = document.body.style.overflow
    document.body.style.overflow = 'hidden'
    closeButtonRef.current?.focus()
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') setOpen(false)
    }
    window.addEventListener('keydown', onKeyDown)
    return () => {
      document.body.style.overflow = previousOverflow
      window.removeEventListener('keydown', onKeyDown)
    }
  }, [open])

  const go = (path: string) => {
    setOpen(false)
    const item = APP_NAVIGATION_ITEMS.find((candidate) => candidate.path === path)
    if (item && isNavigationItemActive(item, pathname) && !onNavigate) return
    navigate(path)
  }

  const isSignedOut = status === 'signedOut' || status === 'booting'
  const isGuest = status === 'guest'

  return (
    <div className={`mobile-nav ${className}`.trim()}>
      <button
        type="button"
        className="mobile-nav__trigger"
        aria-label={t('nav.openMenuAria')}
        aria-controls={panelId}
        aria-expanded={open}
        disabled={disabled}
        onClick={() => setOpen(true)}
      >
        <Icon name="menu" size={24} bold />
      </button>

      {/* 랜딩 상단바의 backdrop-filter는 fixed 자식의 기준 좌표를 상단바로 가둔다.
          레이어를 body로 보내야 패널이 뷰포트 전체를 덮고 배너보다 확실히 위에 선다. */}
      {createPortal(
        <div className="mobile-nav__layer" data-open={open ? 'true' : 'false'} aria-hidden={!open}>
          <button
            type="button"
            className="mobile-nav__backdrop"
            aria-label={t('nav.closeMenuAria')}
            tabIndex={open ? 0 : -1}
            onClick={() => setOpen(false)}
          />
          <aside id={panelId} className="mobile-nav__panel" aria-label={t('nav.mainMenuAria')}>
            <div className="mobile-nav__head">
              <button type="button" className="mobile-nav__brand" onClick={() => go('/home')}>
                핑 <span>PING</span> - {t('app.tagline')}
              </button>
              <button
                ref={closeButtonRef}
                type="button"
                className="mobile-nav__close"
                aria-label={t('nav.closeMenuAria')}
                tabIndex={open ? 0 : -1}
                onClick={() => setOpen(false)}
              >
                <Icon name="close" size={22} />
              </button>
            </div>

            <nav className="mobile-nav__items">
              {APP_NAVIGATION_ITEMS.map((item) => {
                const active = isNavigationItemActive(item, pathname)
                return (
                  <button
                    key={item.id}
                    type="button"
                    className="mobile-nav__item"
                    aria-current={active ? 'page' : undefined}
                    tabIndex={open ? 0 : -1}
                    onClick={() => go(item.path)}
                  >
                    <Icon name={item.icon} size={22} filled={active} />
                    <span>{t(item.title)}</span>
                  </button>
                )
              })}
            </nav>

            <div className="mobile-nav__utility">
              <ThemeToggle className="mobile-nav__theme" />
            </div>

            <div className="mobile-nav__foot">
              {isSignedOut ? (
                <button type="button" tabIndex={open ? 0 : -1} onClick={() => go('/login')}>
                  {t('login.startCta')}
                </button>
              ) : isGuest ? (
                <button
                  type="button"
                  tabIndex={open ? 0 : -1}
                  onClick={() => {
                    setOpen(false)
                    signOut()
                    routerNavigate('/login', {
                      replace: true,
                      state: { from: locationPath(location) },
                    })
                  }}
                >
                  {t('nav.guestBrowsingLogin')}
                </button>
              ) : (
                <button type="button" tabIndex={open ? 0 : -1} onClick={() => go('/my')}>
                  {(member?.nickname ?? member?.email ?? t('nav.myAccount'))} · {t('nav.manageAccount')}
                </button>
              )}
            </div>
          </aside>
        </div>,
        document.body,
      )}
    </div>
  )
}

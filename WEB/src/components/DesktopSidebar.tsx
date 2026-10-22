import { useLocation, useNavigate } from 'react-router-dom'
import { Icon } from './Icon'
import { useAuthStore } from '../stores/authStore'
import { locationPath } from '../domain/navigation'
import { APP_NAVIGATION_ITEMS, isNavigationItemActive } from './appNavigation'
import { ThemeToggle } from './ThemeToggle'
import './DesktopSidebar.css'
import { useLocale } from '../i18n/LocaleProvider'

/**
 * 넓은 화면(≥1024px)에서 하단 탭바 대신 서는 왼쪽 네비게이션.
 *
 * 탭 구성은 `appNavigation.ts` 에서 모바일 하단 탭과 함께 가져온다.
 *
 * 데스크톱에는 "지금 누구로 들어와 있는가"가 안 보인다 — 모바일은 MY 탭에서
 * 확인하지만 여기서는 사이드바 아래에 계속 띄워 둔다. 게스트면 로그인 유도가 된다.
 *
 * 공개 랜딩(`/home`)도 이 사이드바를 쓴다. 앱과 랜딩이 서로 다른 네비게이션을 그리면
 * 둘 중 하나는 반드시 뒤처지므로 컴포넌트를 하나만 둔다. 다만 랜딩에는 세션이 없는
 * 방문자가 오므로 이동 방법이 다르다 — 그쪽은 게스트 세션을 먼저 발급해야 해서
 * `onNavigate` 로 자기 방식을 넣는다. 안 주면 그냥 라우터로 간다(앱 안쪽).
 */
export function DesktopSidebar({ onNavigate }: { onNavigate?: (path: string) => void } = {}) {
  const routerNavigate = useNavigate()
  const location = useLocation()
  const { pathname } = location
  const status = useAuthStore((state) => state.status)
  const member = useAuthStore((state) => state.member)
  const signOut = useAuthStore((state) => state.signOut)
  const { t } = useLocale()

  const navigate = onNavigate ?? routerNavigate
  const isGuest = status === 'guest'
  // 랜딩에서만 나오는 상태다. 앱 안쪽은 AuthGate 가 로그아웃을 통과시키지 않는다.
  const isSignedOut = status === 'signedOut' || status === 'booting'

  return (
    <aside className="sidebar" aria-label={t('nav.mainMenuAria')}>
      <div className="sidebar__head">
        <div className="sidebar__brand-row">
          <button type="button" className="sidebar__brand" onClick={() => routerNavigate('/home')}>
            핑 <span>PING</span> - {t('app.tagline')}
          </button>
          <span className="sidebar__web-badge">WEB</span>
        </div>
        <p>{t('nav.sidebarTagline')}</p>
      </div>

      <span className="sidebar__section-title">{t('nav.browseSection')}</span>
      <nav className="sidebar__nav">
        {APP_NAVIGATION_ITEMS.map((item) => {
          const active = isNavigationItemActive(item, pathname)
          return (
            <button
              key={item.id}
              type="button"
              className="sidebar__item"
              aria-current={active ? 'page' : undefined}
              style={active && item.accent ? { color: item.accent } : undefined}
              onClick={() => {
                // 랜딩은 활성 홈 탭을 자체 스크롤 동작으로 쓰므로 주입된 핸들러는 호출한다.
                if (!active || onNavigate) navigate(item.path)
              }}
            >
              <Icon name={item.icon} size={22} />
              <span>{t(item.title)}</span>
            </button>
          )
        })}
      </nav>

      <div className="sidebar__utility">
        <button type="button" onClick={() => navigate('/my/settings')}>
          <Icon name="settings" size={18} />
          {t('common.settings')}
        </button>
        <ThemeToggle className="sidebar__theme" />
      </div>

      <div className="sidebar__foot">
        {isSignedOut ? (
          <button
            type="button"
            className="sidebar__signin"
            onClick={() => routerNavigate('/login')}
          >
            {t('login.startCta')}
          </button>
        ) : isGuest ? (
          <>
            <div className="sidebar__account">
              <span className="sidebar__avatar">G</span>
              <span className="sidebar__account-copy">
                <strong>{t('common.guest')}</strong>
                <small><i /> {t('nav.browsing')}</small>
              </span>
            </div>
            <button
              type="button"
              className="sidebar__login"
              onClick={() => {
                signOut()
                routerNavigate('/login', {
                  replace: true,
                  state: { from: locationPath(location) },
                })
              }}
            >
              {t('common.login')}
            </button>
          </>
        ) : (
          <button type="button" className="sidebar__me" onClick={() => navigate('/my')}>
            <span className="sidebar__avatar">
              {(member?.nickname ?? member?.email ?? 'M').slice(0, 1).toUpperCase()}
            </span>
            <span className="sidebar__account-copy">
              <strong>{member?.nickname ?? t('nav.my')}</strong>
              <small>{member?.email ?? t('nav.manageMyAccount')}</small>
            </span>
            <Icon name="chevron_right" size={18} />
          </button>
        )}
      </div>
    </aside>
  )
}

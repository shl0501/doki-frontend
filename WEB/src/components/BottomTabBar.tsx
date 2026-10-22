import { useLocation, useNavigate } from 'react-router-dom'
import { Icon } from './Icon'
import { APP_NAVIGATION_ITEMS, isNavigationItemActive } from './appNavigation'
import { useLocale } from '../i18n/LocaleProvider'
import './BottomTabBar.css'

/**
 * 하단 탭바. DESIGN.md §2.2 / iOS `SharedComponents.CustomBottomBar`.
 *
 * 5탭: 홈 / 탐색 / 숏츠 / 통화 / MY. 아이콘 위, 라벨 아래.
 * (홈은 공개 랜딩 `/` 다 — 로그아웃 상태에서도 열리는 화면이라 앱의 첫 칸이 된다.)
 * 활성 배경은 홈·탐색·숏츠·MY 가 primaryText, **통화만 callGreen** 이다.
 */
export function BottomTabBar({ floating = false }: { floating?: boolean } = {}) {
  const navigate = useNavigate()
  const { pathname } = useLocation()
  const { t } = useLocale()

  return (
    <nav className={`tabbar${floating ? ' tabbar--floating' : ''}`} aria-label={t('nav.mainMenuAria')}>
      <div className="tabbar__card">
        {APP_NAVIGATION_ITEMS.map((tab) => {
          const active = isNavigationItemActive(tab, pathname)
          return (
            <button
              key={tab.id}
              type="button"
              className="tabbar__item pressable"
              aria-current={active ? 'page' : undefined}
              onClick={() => {
                // 현재 탭을 다시 눌러 같은 주소를 히스토리에 중복으로 쌓지 않는다.
                if (!active) navigate(tab.path)
              }}
            >
              <span
                className="tabbar__icon"
                style={active ? { background: tab.accent } : undefined}
              >
                <Icon
                  name={tab.icon}
                  size={22}
                  filled={active}
                  color={active ? '#fff' : 'var(--secondary-text)'}
                />
              </span>
              <span
                className="tabbar__label"
                style={{ color: active ? tab.accent : 'var(--secondary-text)' }}
              >
                {t(tab.title)}
              </span>
            </button>
          )
        })}
      </div>
    </nav>
  )
}

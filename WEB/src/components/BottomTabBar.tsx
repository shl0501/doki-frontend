import { useLocation, useNavigate } from 'react-router-dom'
import { Icon } from './Icon'
import './BottomTabBar.css'

/**
 * 하단 탭바. DESIGN.md §2.2 / iOS `SharedComponents.CustomBottomBar`.
 *
 * 4탭: 탐색 / 숏츠 / 통화 / MY. 아이콘 위, 라벨 아래.
 * 활성 배경은 탐색·숏츠·MY 가 primaryText, **통화만 callGreen** 이다.
 */
interface Tab {
  id: string
  title: string
  icon: string
  path: string
  /** 이 탭에 속한 경로 접두어들 — 하위 화면에서도 탭이 켜져 보여야 한다. */
  match: string[]
  accent: string
}

const TABS: Tab[] = [
  {
    id: 'explore',
    title: '탐색',
    icon: 'explore',
    path: '/explore',
    // 검색은 탐색에서 열린다 — 그 화면에 있는 동안에도 탐색 탭이 켜져 있어야 한다.
    match: ['/explore', '/search'],
    accent: 'var(--primary-text)',
  },
  {
    id: 'shorts',
    title: '숏츠',
    icon: 'smart_display',
    path: '/shorts',
    match: ['/shorts'],
    accent: 'var(--primary-text)',
  },
  {
    id: 'chat',
    title: '통화',
    icon: 'videocam',
    path: '/chat',
    match: ['/chat', '/following', '/call'],
    accent: 'var(--call-green)',
  },
  {
    id: 'my',
    title: 'MY',
    icon: 'person',
    path: '/my',
    match: ['/my'],
    accent: 'var(--primary-text)',
  },
]

export function BottomTabBar({ floating = false }: { floating?: boolean } = {}) {
  const navigate = useNavigate()
  const { pathname } = useLocation()

  return (
    <nav className={`tabbar${floating ? ' tabbar--floating' : ''}`} aria-label="주요 메뉴">
      <div className="tabbar__card">
        {TABS.map((tab) => {
          const active = tab.match.some(
            (prefix) => pathname === prefix || pathname.startsWith(`${prefix}/`),
          )
          return (
            <button
              key={tab.id}
              type="button"
              className="tabbar__item"
              aria-current={active ? 'page' : undefined}
              onClick={() => navigate(tab.path)}
            >
              <span
                className="tabbar__icon"
                style={active ? { background: tab.accent } : undefined}
              >
                <Icon
                  name={tab.icon}
                  size={17}
                  filled={active}
                  color={active ? '#fff' : 'var(--secondary-text)'}
                />
              </span>
              <span
                className="tabbar__label"
                style={{ color: active ? tab.accent : 'var(--secondary-text)' }}
              >
                {tab.title}
              </span>
            </button>
          )
        })}
      </div>
    </nav>
  )
}

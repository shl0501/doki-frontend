export interface AppNavigationItem {
  id: string
  title: string
  icon: string
  path: string
  /** 이 탭에 속한 경로 접두어들 — 하위 화면에서도 현재 메뉴로 표시한다. */
  match: string[]
  accent: string
}

/** 모바일 하단 탭과 데스크톱 사이드바가 함께 쓰는 앱의 최상위 내비게이션. */
export const APP_NAVIGATION_ITEMS: AppNavigationItem[] = [
  {
    id: 'home',
    title: '홈',
    icon: 'home',
    path: '/',
    /*
     * 공개 랜딩(`/`)이 곧 홈이다. 로그아웃 상태에서도 열리는 유일한 최상위 화면이라
     * 캐릭터 격자·숏츠 레일이 여기 다 있고, 나머지 탭은 그 안쪽을 바로 여는 지름길이다.
     *
     * match 에 `'/'` 하나만 두는 게 중요하다. 접두어 규칙이 `pathname === prefix` 이거나
     * `pathname.startsWith(prefix + '/')` 인데, `'/'` 는 뒤쪽이 `'//'` 가 되어 절대 안 걸린다.
     * 그래서 정확히 `/` 일 때만 활성이고 다른 탭을 잡아먹지 않는다.
     */
    match: ['/'],
    accent: 'var(--primary-text)',
  },
  {
    id: 'explore',
    title: '탐색',
    icon: 'explore',
    path: '/explore',
    // 검색은 탐색에서 열린다.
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

export function isNavigationItemActive(
  item: Pick<AppNavigationItem, 'match'>,
  pathname: string,
): boolean {
  return item.match.some((prefix) => pathname === prefix || pathname.startsWith(`${prefix}/`))
}

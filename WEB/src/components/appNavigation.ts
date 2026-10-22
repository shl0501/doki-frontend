export interface AppNavigationItem {
  id: string
  title: string
  icon: string
  path: string
  /** 이 탭에 속한 경로 접두어들 — 하위 화면에서도 현재 메뉴로 표시한다. */
  match: string[]
  accent: string
}

/** 햄버거 메뉴와 데스크톱 사이드바가 함께 쓰는 웹의 최상위 내비게이션. */
export const APP_NAVIGATION_ITEMS: AppNavigationItem[] = [
  {
    id: 'home',
    title: 'nav.home',
    icon: 'home',
    path: '/home',
    /*
     * 공개 랜딩(`/home`)이 곧 홈이다. 로그아웃 상태에서도 열리는 유일한 최상위 화면이라
     * 캐릭터 격자·숏츠 레일이 여기 다 있고, 나머지 탭은 그 안쪽을 바로 여는 지름길이다.
     *
     * 루트(`/`)는 주소 정규화를 위해 `/home`으로 곧바로 보낸다.
     */
    match: ['/home'],
    accent: 'var(--romance)',
  },
  {
    id: 'explore',
    title: 'nav.explore',
    icon: 'explore',
    path: '/explore',
    match: ['/explore'],
    accent: 'var(--romance)',
  },
  {
    id: 'shorts',
    title: 'common.shorts',
    icon: 'smart_display',
    path: '/shorts',
    match: ['/shorts'],
    accent: 'var(--romance)',
  },
  {
    id: 'chat',
    title: 'nav.calls',
    icon: 'videocam',
    path: '/chat',
    match: ['/chat', '/call'],
    accent: 'var(--romance)',
  },
  {
    id: 'my',
    title: 'nav.my',
    icon: 'person',
    path: '/my',
    // `/following`(관심 캐릭터 전체 보기)은 MY 안쪽 화면이다. 통화에 묶여 있어서
    // 목록을 열면 사이드바가 "통화"를 현재 위치로 잘못 표시했다.
    match: ['/my', '/following'],
    accent: 'var(--romance)',
  },
]

export function isNavigationItemActive(
  item: Pick<AppNavigationItem, 'match'>,
  pathname: string,
): boolean {
  return item.match.some((prefix) => pathname === prefix || pathname.startsWith(`${prefix}/`))
}

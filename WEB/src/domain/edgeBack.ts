/**
 * 엣지 스와이프 뒤로가기의 목적지 — iOS `ContentView.edgeBackTarget` 대응.
 *
 * 각 화면의 뒤로 버튼 배선과 같은 값을 봐야 한다 — 한쪽만 고치면 버튼과 제스처가 서로 다른
 * 곳으로 데려간다. iOS 는 `previousScreen`/`*ReturnScreen` 을 기억해 두는데, 웹은 히스토리가
 * 그 역할이라 `'back'`(= `navigate(-1)`) 으로 표현한다.
 *
 * `null` 이면 스와이프를 받지 않는다: 탭 루트(갈 곳이 없다)와 통화 계열(스와이프 한 번에
 * 통화가 끊기면 사고라, 명시적인 버튼만 받는다), 로그인.
 *
 * `/shorts/player → /shorts` 는 iOS(`.shortsPlayer → .settings`)와 **의도적으로 다르다**: iOS 에서
 * 그 화면은 설정(MY)에서만 열리는 별도 스크린이고 그리드에서는 fullScreenCover 다. 웹은 `/shorts`
 * 그리드에서만 진입하므로 그리드로 돌아간다.
 */
export type EdgeBackTarget = 'back' | string | null

export function edgeBackTarget(pathname: string): EdgeBackTarget {
  if (pathname === '/search') return '/explore'
  if (pathname.startsWith('/search/results')) return '/search'
  if (pathname === '/my/settings' || pathname === '/my/plans' || pathname === '/my/morning-call') return '/my'
  if (pathname.startsWith('/shorts/player')) return '/shorts'
  if (pathname.startsWith('/characters/')) return 'back'
  if (pathname === '/following') return 'back'
  if (/^\/chat\/[^/]+/.test(pathname)) return 'back'
  if (/^\/call\/[^/]+\/stage/.test(pathname)) return 'back'
  // 탭 루트(/explore /shorts /chat /my)·로그인·통화 연결/통화 화면
  return null
}

import { useRef } from 'react'
import { Outlet, useLocation } from 'react-router-dom'
import { DesktopSidebar } from './DesktopSidebar'
import { MobileNavigationDrawer } from './MobileNavigationDrawer'
import { Toast } from './Toast'
import { PageErrorBoundary } from './PageErrorBoundary'
import { useDragScroll } from '../hooks/useDragScroll'
import { useEdgeSwipeBack } from '../hooks/useEdgeSwipeBack'

/**
 * 앱 셸. 좁은 웹은 햄버거형 왼쪽 메뉴, 넓은 화면(≥1024px)은 고정 사이드바를 쓴다.
 *
 * 햄버거는 hidesMobileNavigation 목록(채팅방·팔로잉·플랜·결제·본인인증·설정·모닝콜·충전소)에서만 숨긴다.
 * 제목 있는 상세 헤더(ScreenHeader)를 쓰는 화면은 이 목록에 넣는다. 버튼을 오른쪽으로 옮기면 제목을 가린다.
 * 프로필·통화·숏츠 플레이어에서는 좌상단 뒤로가기와 겹치지 않게 그 오른쪽에 둔다.
 * 햄버거는 .app-canvas 층(isolation: isolate) 안에 두어 갤러리 뷰어·시트·확인창·체험 벽이 덮을 수 있게 한다.
 *
 * 데스크톱에서는 이 목록을 쓰지 않는다. 고정 사이드바는 어느 화면에 있든 서 있다.
 */
function hidesMobileNavigation(pathname: string): boolean {
  if (pathname.startsWith('/following')) return true
  if (pathname.startsWith('/my/plans')) return true
  if (pathname.startsWith('/my/payments')) return true
  if (pathname.startsWith('/my/settings')) return true
  if (pathname.startsWith('/my/morning-call')) return true
  if (pathname.startsWith('/my/credits')) return true
  if (pathname.startsWith('/payments/')) return true
  if (pathname.startsWith('/identity-verification')) return true
  // /chat 은 목록이라 보이고, /chat/:id 는 채팅방이라 숨긴다.
  if (/^\/chat\/[^/]+/.test(pathname)) return true
  return false
}

/** 실제 세로 영상 무대만 9:16을 유지한다. 스테이지 선택은 일반 웹 폭을 쓴다. */
function isCallMediaScreen(pathname: string): boolean {
  return /^\/call\/[^/]+\/(connecting|video)$/.test(pathname)
}

/** 화면이 스크롤을 직접 관리하는 곳(스냅 페이징·통화). 셸이 대신 스크롤하면 안 된다. */
function ownsScroll(pathname: string): boolean {
  return (
    pathname.startsWith('/shorts/player') ||
    pathname.startsWith('/call/') ||
    // 무료 크레딧 충전소 — 열린 충전소의 iframe 이 본문 높이를 채운다.
    pathname.startsWith('/my/credits') ||
    pathname.startsWith('/explore') ||
    pathname.startsWith('/characters/') ||
    /^\/chat\/[^/]+/.test(pathname)
  )
}

/**
 * 넓은 화면에서 본문을 얼마나 벌릴지.
 *
 * 세로 미디어가 본체인 화면(탐색 스와이프·숏츠 플레이어·통화)은 넓혀도 얻는 게 없다 —
 * 9:16 영상을 1500px 로 늘리면 위아래가 잘리거나 양옆이 검게 남는다. 그래서 이 셋은
 * 폰 폭을 유지하고 가운데 세운다. 나머지(채팅·목록·설정)는 웹 폭으로 편다.
 */
function keepsPhoneWidth(pathname: string): boolean {
  return (
    pathname.startsWith('/explore') ||
    pathname.startsWith('/shorts/player') ||
    isCallMediaScreen(pathname)
  )
}

export function AppShell() {
  const { pathname } = useLocation()
  const isCall = pathname.startsWith('/call/')
  const isCallHub = pathname === '/chat'
  const isProfile = pathname.startsWith('/characters/')
  const isCallMedia = isCallMediaScreen(pathname)
  const isExplore = pathname.startsWith('/explore')
  const isShortsGrid = pathname === '/shorts' || pathname === '/shorts/'
  const isShortsPlayer = pathname.startsWith('/shorts/player')
  const isImmersive = isCallMedia || isExplore || isShortsPlayer
  // 좌상단 뒤로가기와 겹치지 않게 햄버거를 그 오른쪽에 둔다.
  const usesContextNavigation = isProfile || isCall || isShortsPlayer
  const showsMobileNavigation = !hidesMobileNavigation(pathname)
  const canvasRef = useRef<HTMLDivElement>(null)
  const screenDrag = useDragScroll<HTMLDivElement>('y', !ownsScroll(pathname))
  // 왼쪽 가장자리 스와이프 → 뒤로 (iOS HIG 제스처). 목적지는 domain/edgeBack.ts.
  useEdgeSwipeBack(canvasRef)

  const phoneWidth = keepsPhoneWidth(pathname)

  return (
    <div className="app-frame">
      <DesktopSidebar />
      <div
        className={`app-canvas${phoneWidth ? ' app-canvas--phone' : ' app-canvas--wide'}${isImmersive ? ' app-canvas--immersive' : ''}${isCall ? ' app-canvas--call' : ''}${isCallHub ? ' app-canvas--call-hub' : ''}${isProfile ? ' app-canvas--profile' : ''}${isExplore ? ' app-canvas--explore' : ''}${isShortsGrid ? ' app-canvas--shorts-grid' : ''}${isShortsPlayer ? ' app-canvas--shorts-player' : ''}`}
        ref={canvasRef}
      >
        {showsMobileNavigation && (
          <MobileNavigationDrawer
            // 숏츠 플레이어도 폰 폭에서는 햄버거를 걷는다 — 앱 재생기 위에는 닫기 하나뿐이다(iOS topBar).
            className={`${usesContextNavigation ? 'mobile-nav--context' : ''}${isCallMedia || isShortsPlayer ? ' mobile-nav--full-canvas' : ''}`.trim()}
          />
        )}
        <div
          className={`app-screen${ownsScroll(pathname) ? ' app-screen--fixed' : ''}${isImmersive ? ' app-screen--immersive' : ''}`}
          {...screenDrag}
        >
          <PageErrorBoundary key={pathname}>
            <Outlet />
          </PageErrorBoundary>
        </div>
        <Toast />
      </div>
    </div>
  )
}

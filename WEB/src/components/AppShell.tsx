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
 * 상세 화면(통화 3단계·프로필·채팅방·팔로잉·플랜)에서는
 * 햄버거까지 숨겨 콘텐츠와 뒤로가기 버튼을 가리지 않는다.
 * 숏츠 플레이어는 브라우저 폭이 줄어 고정 사이드바가 사라져도 메뉴 진입점을 유지한다.
 *
 * 데스크톱에서는 이 목록을 쓰지 않는다. 고정 사이드바는 어느 화면에 있든 서 있다.
 */
function hidesMobileNavigation(pathname: string): boolean {
  if (pathname.startsWith('/following')) return true
  if (pathname.startsWith('/my/plans')) return true
  if (pathname.startsWith('/my/payments')) return true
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
      {showsMobileNavigation && <MobileNavigationDrawer className={usesContextNavigation ? 'mobile-nav--context' : ''} />}
      <div
        className={`app-canvas${phoneWidth ? ' app-canvas--phone' : ' app-canvas--wide'}${isImmersive ? ' app-canvas--immersive' : ''}${isCall ? ' app-canvas--call' : ''}${isCallHub ? ' app-canvas--call-hub' : ''}${isProfile ? ' app-canvas--profile' : ''}${isExplore ? ' app-canvas--explore' : ''}${isShortsGrid ? ' app-canvas--shorts-grid' : ''}${isShortsPlayer ? ' app-canvas--shorts-player' : ''}`}
        ref={canvasRef}
      >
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

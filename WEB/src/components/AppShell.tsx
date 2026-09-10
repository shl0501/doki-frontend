import { useRef } from 'react'
import { Outlet, useLocation } from 'react-router-dom'
import { BottomTabBar } from './BottomTabBar'
import { DesktopSidebar } from './DesktopSidebar'
import { Toast } from './Toast'
import { useEdgeSwipeBack } from '../hooks/useEdgeSwipeBack'

/**
 * 앱 셸. 좁은 화면은 고정 모바일 캔버스 + 하단 탭바(iOS `ContentView` 대응),
 * 넓은 화면(≥1024px)은 왼쪽 사이드바 + 넓은 본문이다.
 *
 * **탭바 숨김 목록은 iOS `showsBottomBar` 를 그대로 옮긴 것이다.**
 * 몰입/상세 화면(탐색·숏츠 플레이어·통화 3단계·프로필·채팅방·팔로잉·플랜)에서 숨긴다.
 * iOS 는 `screen` enum 을 봤고 웹은 경로를 본다 — 목록 자체는 같다.
 *
 * 데스크톱에서는 이 목록을 쓰지 않는다. 사이드바는 어느 화면에 있든 서 있어야
 * 웹처럼 읽히고, 탭바를 숨기던 이유(작은 화면에서 몰입을 깨지 않기)가 없다.
 */
function hidesBottomBar(pathname: string): boolean {
  if (pathname.startsWith('/shorts/player')) return true
  if (pathname.startsWith('/characters/')) return true
  if (pathname.startsWith('/following')) return true
  if (pathname.startsWith('/call/')) return true
  if (pathname.startsWith('/my/plans')) return true
  if (pathname.startsWith('/my/payments')) return true
  if (pathname.startsWith('/payments/')) return true
  if (pathname.startsWith('/identity-verification')) return true
  // /chat 은 목록이라 보이고, /chat/:id 는 채팅방이라 숨긴다.
  if (/^\/chat\/[^/]+/.test(pathname)) return true
  return false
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

/** 탐색에서는 탭바를 사진 위에 투명하게 띄운다 (iOS ContentView.overlaysBottomBar). */
function overlaysBottomBar(pathname: string): boolean {
  return pathname.startsWith('/explore')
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
    pathname.startsWith('/call/')
  )
}

export function AppShell() {
  const { pathname } = useLocation()
  const isCall = pathname.startsWith('/call/')
  const isExplore = pathname.startsWith('/explore')
  const isShortsPlayer = pathname.startsWith('/shorts/player')
  const isImmersive = isCall || isExplore || isShortsPlayer
  const overlays = overlaysBottomBar(pathname)
  const showsBar = overlays || !hidesBottomBar(pathname)
  const canvasRef = useRef<HTMLDivElement>(null)
  // 왼쪽 가장자리 스와이프 → 뒤로 (iOS HIG 제스처). 목적지는 domain/edgeBack.ts.
  useEdgeSwipeBack(canvasRef)

  const phoneWidth = keepsPhoneWidth(pathname)

  return (
    <div className="app-frame">
      <DesktopSidebar />
      <div
        className={`app-canvas${phoneWidth ? ' app-canvas--phone' : ' app-canvas--wide'}${isImmersive ? ' app-canvas--immersive' : ''}${isCall ? ' app-canvas--call' : ''}${isExplore ? ' app-canvas--explore' : ''}${isShortsPlayer ? ' app-canvas--shorts-player' : ''}`}
        ref={canvasRef}
      >
        <div className={`app-screen${ownsScroll(pathname) ? ' app-screen--fixed' : ''}${isImmersive ? ' app-screen--immersive' : ''}`}>
          <Outlet />
        </div>
        {showsBar && <BottomTabBar floating={overlays} />}
        <Toast />
      </div>
    </div>
  )
}

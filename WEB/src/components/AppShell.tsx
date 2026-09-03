import { useRef } from 'react'
import { Outlet, useLocation } from 'react-router-dom'
import { BottomTabBar } from './BottomTabBar'
import { Toast } from './Toast'
import { useEdgeSwipeBack } from '../hooks/useEdgeSwipeBack'

/**
 * 고정 모바일 캔버스 + 탭바. iOS `ContentView` 의 VStack 구조 대응.
 *
 * **탭바 숨김 목록은 iOS `showsBottomBar` 를 그대로 옮긴 것이다.**
 * 몰입/상세 화면(탐색·숏츠 플레이어·통화 3단계·프로필·채팅방·팔로잉·플랜)에서 숨긴다.
 * iOS 는 `screen` enum 을 봤고 웹은 경로를 본다 — 목록 자체는 같다.
 */
function hidesBottomBar(pathname: string): boolean {
  if (pathname.startsWith('/shorts/player')) return true
  if (pathname.startsWith('/characters/')) return true
  if (pathname.startsWith('/following')) return true
  if (pathname.startsWith('/call/')) return true
  if (pathname.startsWith('/my/plans')) return true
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

export function AppShell() {
  const { pathname } = useLocation()
  const overlays = overlaysBottomBar(pathname)
  const showsBar = overlays || !hidesBottomBar(pathname)
  const canvasRef = useRef<HTMLDivElement>(null)
  // 왼쪽 가장자리 스와이프 → 뒤로 (iOS HIG 제스처). 목적지는 domain/edgeBack.ts.
  useEdgeSwipeBack(canvasRef)

  return (
    <div className="app-canvas" ref={canvasRef}>
      <div className={`app-screen${ownsScroll(pathname) ? ' app-screen--fixed' : ''}`}>
        <Outlet />
      </div>
      {showsBar && <BottomTabBar floating={overlays} />}
      <Toast />
    </div>
  )
}

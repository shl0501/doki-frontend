import { lazy, Suspense, useEffect } from 'react'
import { Navigate, Outlet, Route, Routes, useLocation, useParams } from 'react-router-dom'
import { AppShell } from './components/AppShell'
import { useAuthStore } from './stores/authStore'
import { useConsentStore } from './stores/consentStore'
import { useStageStore } from './stores/stageStore'

/*
 * 라우트는 lazy chunk 로 나눈다. 통화 계층은 WebRTC·미디어 캐시까지 끌고 오므로
 * 첫 화면(로그인·탐색)에 그 무게를 얹지 않는다.
 */
const LoginPage = lazy(() => import('./pages/LoginPage'))
const TermsConsentPage = lazy(() => import('./pages/TermsConsentPage'))
const ExplorePage = lazy(() => import('./pages/explore/ExplorePage'))
const SearchPage = lazy(() => import('./pages/search/SearchPage'))
const SearchResultsPage = lazy(() => import('./pages/search/SearchResultsPage'))
const ShortsGridPage = lazy(() => import('./pages/shorts/ShortsGridPage'))
const ShortsPlayerPage = lazy(() => import('./pages/shorts/ShortsPlayerPage'))
const ChatListPage = lazy(() => import('./pages/chat/ChatListPage'))
const ChatRoomPage = lazy(() => import('./pages/chat/ChatRoomPage'))
const FollowingPage = lazy(() => import('./pages/chat/FollowingPage'))
const ProfilePage = lazy(() => import('./pages/profile/ProfilePage'))
const MyPage = lazy(() => import('./pages/my/MyPage'))
const SettingsDetailPage = lazy(() => import('./pages/my/SettingsDetailPage'))
const PlansPage = lazy(() => import('./pages/my/PlansPage'))
const MorningCallPage = lazy(() => import('./pages/my/MorningCallPage'))
const CallStagePickerPage = lazy(() => import('./pages/call/CallStagePickerPage'))
const CallConnectingPage = lazy(() => import('./pages/call/CallConnectingPage'))
const VideoCallPage = lazy(() => import('./pages/call/VideoCallPage'))

function ScreenFallback() {
  return <div className="spinner spinner--page" />
}

/**
 * iOS `AppRootView` 의 3-way 게이트 + `ContentView.task { RelationshipStage.refresh() }` 재현.
 *
 * needsTermsConsent → 동의 화면(제자리 렌더 — 라우트가 아니라서 딥링크 포함 전 경로를
 * 막는다) / canAccessApp → 앱 / 그 외 → 로그인. 게스트는 동의를 거치지 않는다
 * (iOS AuthManager.needsTermsConsent 와 동일).
 *
 * 관계 단계는 화면마다 흩어져 쓰이는데(잠금·뱃지·고백 버튼) 목록을 부르지 않는 화면에서
 * 먼저 열릴 수 있다. 인증이 서면 한 번 채워 둔다.
 */
function AuthGate() {
  const status = useAuthStore((state) => state.status)
  const member = useAuthStore((state) => state.member)
  const bootstrap = useAuthStore((state) => state.bootstrap)
  const refreshStages = useStageStore((state) => state.refresh)
  const hasAgreed = useConsentStore((state) => state.hasAgreedRequiredTerms)
  // 동의 완료 순간 다시 그려지도록 revision 을 구독한다.
  useConsentStore((state) => state.revision)
  const location = useLocation()

  useEffect(() => {
    bootstrap()
  }, [bootstrap])

  useEffect(() => {
    if (status === 'guest' || status === 'member') void refreshStages()
  }, [status, refreshStages])

  if (status === 'booting') return <ScreenFallback />
  if (status === 'signedOut') {
    return <Navigate to="/login" replace state={{ from: location.pathname }} />
  }
  if (status === 'member' && member && !hasAgreed(member.id)) {
    return (
      <Suspense fallback={<ScreenFallback />}>
        <div className="app-canvas">
          <TermsConsentPage />
        </div>
      </Suspense>
    )
  }
  return <Outlet />
}

/**
 * 캐릭터+스테이지별 리마운트. iOS `.id("call-\(id)-\(stage)")` 재현.
 *
 * 이게 없으면 2단계로 통화하고 나온 뒤 1단계로 들어갈 때 컴포넌트가 재사용돼서
 * 이전 단계의 클립이 계속 재생된다(클립은 한 번만 불러오도록 되어 있다).
 */
function KeyedVideoCallPage() {
  const { characterId } = useParams()
  const stage = new URLSearchParams(useLocation().search).get('stage') ?? '0'
  return <VideoCallPage key={`${characterId}-${stage}`} />
}

function KeyedCallConnectingPage() {
  const { characterId } = useParams()
  const stage = new URLSearchParams(useLocation().search).get('stage') ?? '0'
  return <CallConnectingPage key={`connect-${characterId}-${stage}`} />
}

export default function App() {
  return (
    <Suspense fallback={<div className="app-canvas center" />}>
      <Routes>
        <Route path="/login" element={<LoginPage />} />

        <Route element={<AuthGate />}>
          <Route element={<AppShell />}>
            <Route index element={<Navigate to="/explore" replace />} />

            <Route path="/explore" element={<ExplorePage />} />

            <Route path="/search" element={<SearchPage />} />
            <Route path="/search/results" element={<SearchResultsPage />} />

            <Route path="/shorts" element={<ShortsGridPage />} />
            <Route path="/shorts/player" element={<ShortsPlayerPage />} />

            <Route path="/chat" element={<ChatListPage />} />
            <Route path="/chat/:characterId" element={<ChatRoomPage />} />
            <Route path="/following" element={<FollowingPage />} />

            <Route path="/characters/:characterId" element={<ProfilePage />} />

            <Route path="/my" element={<MyPage />} />
            <Route path="/my/settings" element={<SettingsDetailPage />} />
            <Route path="/my/plans" element={<PlansPage />} />
            <Route path="/my/morning-call" element={<MorningCallPage />} />

            <Route path="/call/:characterId/stage" element={<CallStagePickerPage />} />
            <Route path="/call/:characterId/connecting" element={<KeyedCallConnectingPage />} />
            <Route path="/call/:characterId/video" element={<KeyedVideoCallPage />} />

            <Route path="*" element={<Navigate to="/explore" replace />} />
          </Route>
        </Route>
      </Routes>
    </Suspense>
  )
}

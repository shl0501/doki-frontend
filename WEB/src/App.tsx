import { lazy, Suspense, useEffect, useState } from 'react'
import { Navigate, Outlet, Route, Routes, useLocation, useParams } from 'react-router-dom'
import { AppShell } from './components/AppShell'
import { AdultGatePrompt } from './components/AdultGatePrompt'
import { APP_VERSION } from './config/appVersion'
import { PAYMENTS_ENABLED, SUBSCRIPTIONS_ENABLED, WEB_CLOSED, WEB_CLOSED_OPEN_PATHS } from './config/constants'
import WebClosedPage from './pages/WebClosedPage'
import { isUpdateRequired } from './domain/versionCompare'
import { needsProfileSetup, useAuthStore } from './stores/authStore'
import { memberApi } from './api/memberApi'
import { useAudienceStore } from './stores/audienceStore'
import { useFreeAccess } from './stores/pricingStore'
import { useLocale } from './i18n/LocaleProvider'
import { getLocale } from './i18n/locale'
import { useConsentStore } from './stores/consentStore'
import { useRemoteConfigStore } from './stores/remoteConfigStore'
import { useStageStore } from './stores/stageStore'
import { useTermsStore } from './stores/termsStore'
import { useMetaPixelPageView } from './hooks/useMetaPixelPageView'
import ShortsGridPage from './pages/shorts/ShortsGridPage'
import ShortsPlayerPage from './pages/shorts/ShortsPlayerPage'
import { appOnlyPreregisterPath } from './domain/appOnlyFeature'

/*
 * 라우트는 lazy chunk 로 나눈다. 통화 계층은 WebRTC·미디어 캐시까지 끌고 오므로
 * 첫 화면(로그인·탐색)에 그 무게를 얹지 않는다.
 */
const LandingPage = lazy(() => import('./pages/LandingPage'))
const LoginPage = lazy(() => import('./pages/LoginPage'))
const AccountDeletionPage = lazy(() => import('./pages/AccountDeletionPage'))
const LegalDocumentPage = lazy(() => import('./pages/LegalDocumentPage'))
const TermsConsentPage = lazy(() => import('./pages/TermsConsentPage'))
const ProfileSetupPage = lazy(() => import('./pages/ProfileSetupPage'))
const ForceUpdatePage = lazy(() => import('./pages/ForceUpdatePage'))
// 데브 전용 미리보기 — 라우트 자체가 개발 빌드에서만 등록된다.
const CallVisualPreviewPage = lazy(() => import('./pages/dev/CallVisualPreviewPage'))
const StageIntroPreviewPage = lazy(() => import('./pages/dev/StageIntroPreviewPage'))
const VideoRateTunerPage = lazy(() => import('./pages/dev/VideoRateTunerPage'))
const ExplorePage = lazy(() => import('./pages/explore/ExplorePage'))
// 핵심 탭은 메인 번들에 둔다. 배포 전에 열린 탭이 이후 숏츠를 처음 누를 때
// 사라진 lazy chunk를 요청해 빈 화면이 되는 경로를 원천 차단한다.
const ChatListPage = lazy(() => import('./pages/chat/ChatListPage'))
const ChatRoomPage = lazy(() => import('./pages/chat/ChatRoomPage'))
const FollowingPage = lazy(() => import('./pages/chat/FollowingPage'))
const ProfilePage = lazy(() => import('./pages/profile/ProfilePage'))
const MyPage = lazy(() => import('./pages/my/MyPage'))
const SettingsDetailPage = lazy(() => import('./pages/my/SettingsDetailPage'))
const PlansPage = lazy(() => import('./pages/my/PlansPage'))
const OfferwallPage = lazy(() => import('./pages/my/OfferwallPage'))
// 모닝콜은 앱 전용이다(2026-10-07) — 웹의 설정 화면(pages/my/MorningCallPage)은 열지 않고 사전신청으로 보낸다.
const PaymentHistoryPage = lazy(() => import('./pages/payment/PaymentHistoryPage'))
const PaymentReturnPage = lazy(() => import('./pages/payment/PaymentReturnPage'))
const BillingReturnPage = lazy(() => import('./pages/payment/BillingReturnPage'))
const IdentityVerificationPage = lazy(() => import('./pages/payment/IdentityVerificationPage'))
const CallStagePickerPage = lazy(() => import('./pages/call/CallStagePickerPage'))
const CallConnectingPage = lazy(() => import('./pages/call/CallConnectingPage'))
const VideoCallPage = lazy(() => import('./pages/call/VideoCallPage'))

function ScreenFallback() {
  return <div className="spinner spinner--page" />
}

/**
 * iOS `dokilabsApp.body` 의 최상위 게이트 + `.task` 대응.
 *
 * 서버 운영 설정(약관·가격·게임 규칙·최소 버전)이 원본이다. 받아 온 뒤 구버전 차단과
 * 재동의 게이트를 한 번에 판정한다. 강제 업데이트는 **로그인보다 앞**이라 `<Routes>` 바깥에 있다.
 * iOS 처럼 앱을 막고 기다리지 않는다 — 즉시 그리고, 설정이 도착하면 게이트가 뜬다.
 * 약관 버전이 갱신되면 consentStore.revision 이 올라 AuthGate 가 자동 재평가된다
 * (= iOS `refreshTermsConsentGate`).
 */
function RootGate({ children }: { children: React.ReactNode }) {
  const refreshConfig = useRemoteConfigStore((state) => state.refresh)
  const refreshTerms = useTermsStore((state) => state.refresh)
  const activateTermsLocale = useTermsStore((state) => state.activateLocale)
  const bootstrap = useAuthStore((state) => state.bootstrap)
  const minVersion = useRemoteConfigStore((state) => state.values['web.min_version'] ?? '')
  const [configLoaded, setConfigLoaded] = useState(false)
  const status = useAuthStore((state) => state.status)
  const memberId = useAuthStore((state) => state.member?.id ?? null)
  const { locale, setLocale } = useLocale()
  useMetaPixelPageView()

  // 세션 판정은 게이트 안이 아니라 여기서 한다. 공개 랜딩(`/home`)이 AuthGate 바깥에
  // 있어서, 아래에 두면 랜딩은 booting 에서 영영 안 벗어난다.
  useEffect(() => {
    bootstrap()
  }, [bootstrap])

  // 성인인증 상태 — ADULT 항목의 흐림 여부. 인증 주체가 바뀔 때마다 서버 기록으로 맞춘다.
  useEffect(() => {
    if (status === 'booting') return
    void useAudienceStore.getState().refresh(status === 'member')
  }, [status, memberId])

  useEffect(() => {
    let cancelled = false
    void refreshConfig().finally(() => {
      if (!cancelled) setConfigLoaded(true)
    })
    return () => {
      cancelled = true
    }
  }, [refreshConfig])

  useEffect(() => {
    activateTermsLocale(locale)
    void refreshTerms(locale)
  }, [activateTermsLocale, locale, refreshTerms])

  useEffect(() => {
    if (status !== 'guest' && (status !== 'member' || memberId === null)) return
    const controller = new AbortController()
    const initialLocale = getLocale()
    if (status === 'guest') {
      void memberApi.syncGuestPreferences(initialLocale, controller.signal).catch(() => undefined)
      return () => { controller.abort() }
    }
    void memberApi.syncPreferences(initialLocale, controller.signal).then((serverLocale) => {
      if (controller.signal.aborted || getLocale() !== initialLocale) return
      setLocale(serverLocale)
    }).catch(() => undefined)
    return () => { controller.abort() }
  // 언어를 직접 바꿀 때 이 동기화를 다시 돌리면 저장 직전의 서버 값이 선택을 되돌릴 수 있다.
  // 회원이 바뀌거나 로그인 상태가 세워질 때만 한 번 동기화한다.
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [status, memberId, setLocale])

  // 캐시된 min_version 으로도 막힌다 — 마지막에 받은 설정이 "구버전 차단" 이었다면 오프라인이어도 유지.
  const updateRequired = isUpdateRequired(APP_VERSION, minVersion)
  void configLoaded

  if (updateRequired) {
    return (
      <Suspense fallback={<ScreenFallback />}>
        <div key="force-update" className="root-gate">
          <ForceUpdatePage />
        </div>
      </Suspense>
    )
  }
  return children
}

/**
 * iOS `AppRootView` 의 게이트 + `ContentView.task { RelationshipStage.refresh() }` 재현.
 *
 * 순서는 iOS 와 같다: 로그인 안 됨 → /login / 회원 && 재동의 필요 → 동의 화면 /
 * 회원 && 프로필 없음(신규만) → 프로필 설정 / 그 외 → 앱. 동의·프로필은 라우트가 아니라
 * 제자리 렌더라 딥링크 포함 전 경로를 막는다. 게스트는 동의를 거치지 않는다.
 *
 * 관계 단계는 화면마다 흩어져 쓰이는데(잠금·뱃지·고백 버튼) 목록을 부르지 않는 화면에서
 * 먼저 열릴 수 있다. 인증이 서면 한 번 채워 둔다.
 */
function AuthGate() {
  const status = useAuthStore((state) => state.status)
  const member = useAuthStore((state) => state.member)
  const isNewUser = useAuthStore((state) => state.isNewUser)
  const refreshStages = useStageStore((state) => state.refresh)
  const requiresConsent = useConsentStore((state) => state.requiresConsent)
  const hydrateConsent = useConsentStore((state) => state.hydrate)
  const consentHydrated = useConsentStore((state) =>
    member ? state.hydratedMemberIds.has(member.id) : true,
  )
  // 동의 완료·약관 버전 갱신 순간 다시 그려지도록 revision 을 구독한다.
  useConsentStore((state) => state.revision)
  const location = useLocation()

  useEffect(() => {
    if (status === 'guest' || status === 'member') void refreshStages()
  }, [status, refreshStages])

  useEffect(() => {
    if (status === 'member' && member) void hydrateConsent(member.id)
  }, [status, member, hydrateConsent])

  if (status === 'booting') return <ScreenFallback />
  if (status === 'signedOut') {
    return (
      <Navigate
        to="/login"
        replace
        state={{ from: `${location.pathname}${location.search}${location.hash}` }}
      />
    )
  }
  if (status === 'member' && member && !consentHydrated) return <ScreenFallback />
  if (needsProfileSetup({ status, isNewUser, member })) {
    return (
      <Suspense fallback={<ScreenFallback />}>
        <div key="profile-setup" className="root-gate">
          <div className="app-canvas app-canvas--profile-setup">
            <ProfileSetupPage />
          </div>
        </div>
      </Suspense>
    )
  }
  if (status === 'member' && member && requiresConsent(member.id, isNewUser)) {
    return (
      <Suspense fallback={<ScreenFallback />}>
        <div key="consent" className="root-gate">
          <div className="app-canvas">
            <TermsConsentPage />
          </div>
        </div>
      </Suspense>
    )
  }
  return (
    <div key="app" className="root-gate">
      <Outlet />
    </div>
  )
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
  const { pathname } = useLocation()
  // 접속 중단 중에는 게이트(게스트 발급·설정 조회)도 돌리지 않는다 — 안내 화면만 그린다.
  if (WEB_CLOSED && !WEB_CLOSED_OPEN_PATHS.includes(pathname.replace(/\/+$/, ''))) {
    return <WebClosedPage />
  }
  return (
    <RootGate>
      <Suspense fallback={<div className="app-canvas center" />}>
        <Routes>
          {/* 공개 웹사이트의 홈. `/`는 정식 홈 주소인 `/home`으로 정규화하고,
              사용자가 CTA를 눌렀을 때만 앱(`/explore` 이하)으로 들어간다. */}
          <Route path="/" element={<Navigate to="/home" replace />} />
          <Route path="/home" element={<LandingPage />} />
          <Route path="/login" element={<LoginPage />} />
          {/* Google Play 계정 삭제 URL — 로그인 없이 열려야 한다(AuthGate 바깥). */}
          <Route path="/account-deletion" element={<AccountDeletionPage />} />
          {/* 공개 약관(스토어 등록용). 본문은 서버 문서 그대로라 약관을 고치면 따라 바뀐다. */}
          <Route path="/terms" element={<LegalDocumentPage docKey="terms_of_service" titleKey="terms.title.termsOfService" />} />
          <Route path="/privacy" element={<LegalDocumentPage docKey="privacy_policy" titleKey="terms.privacyPolicy" />} />
          {import.meta.env.DEV && <Route path="/dev/call-visuals" element={<CallVisualPreviewPage />} />}
          {import.meta.env.DEV && <Route path="/dev/stage-intro" element={<StageIntroPreviewPage />} />}
          {import.meta.env.DEV && <Route path="/dev/video-rate" element={<VideoRateTunerPage />} />}

          <Route element={<AuthGate />}>
            <Route element={<AppShell />}>

              <Route path="/explore" element={<ExplorePage />} />

              <Route path="/shorts" element={<ShortsGridPage />} />
              <Route path="/shorts/player" element={<ShortsPlayerPage />} />

              <Route path="/chat" element={<ChatListPage />} />
              <Route path="/chat/:characterId" element={<ChatRoomPage />} />
              <Route path="/following" element={<FollowingPage />} />

              <Route path="/characters/:characterId" element={<ProfilePage />} />

              <Route path="/my" element={<MyPage />} />
              <Route path="/my/settings" element={<SettingsDetailPage />} />
              {/* 결제가 없는 동안은 플랜 화면을 딥링크로도 못 열게 한다 — iOS 는 진입점만 없앴지만 웹은 URL 이 실재한다. */}
              <Route
                path="/my/plans"
                element={SUBSCRIPTIONS_ENABLED ? <PlansPage /> : <Navigate to="/my" replace />}
              />
              {/* 무료 크레딧 충전소 — 게스트·무료 접속자·꺼짐(빈 목록)은 화면이 스스로 /my 로 돌려보낸다. */}
              <Route path="/my/credits/free" element={<OfferwallPage />} />
              <Route path="/my/morning-call" element={<Navigate to={appOnlyPreregisterPath('morning_call')} replace />} />
              <Route
                path="/my/payments"
                element={<PaymentHistoryRoute />}
              />
              <Route path="/payments/return" element={<PaymentReturnPage />} />
              <Route path="/payments/billing-return" element={<BillingReturnPage />} />
              <Route path="/identity-verification" element={<IdentityVerificationPage />} />
              <Route
                path="/identity-verification/return"
                element={<IdentityVerificationPage returning />}
              />

              <Route path="/call/:characterId/stage" element={<CallStagePickerPage />} />
              <Route path="/call/:characterId/connecting" element={<KeyedCallConnectingPage />} />
              <Route path="/call/:characterId/video" element={<KeyedVideoCallPage />} />

              <Route path="*" element={<Navigate to="/explore" replace />} />
            </Route>
          </Route>
        </Routes>
      </Suspense>
      {/* 해외 접속자의 "18세 이상" 확인·지역 차단 안내 — 어느 화면에서든 뜬다. */}
      <AdultGatePrompt />
    </RootGate>
  )
}

/** 결제 내역. 결제를 긴급 중단했거나 해외 무료 접속자면 MY 로 돌려보낸다(딥링크도 막는다). */
function PaymentHistoryRoute() {
  const freeAccess = useFreeAccess()
  return PAYMENTS_ENABLED && !freeAccess ? <PaymentHistoryPage /> : <Navigate to="/my" replace />
}

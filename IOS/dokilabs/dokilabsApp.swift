import GoogleSignIn
import KakaoSDKAuth
import SwiftUI

@main
struct dokilabsApp: App {
    /// APNs 토큰 콜백을 받으려면 델리게이트가 필요하다. SwiftUI 앱이라 이 어댑터로 잇는다.
    @UIApplicationDelegateAdaptor(PushAppDelegate.self) private var pushDelegate
    @State private var authManager = AuthManager()
    @AppStorage(LocaleStore.key) private var preferredLocale = LocaleStore.preferred

    init() {
        Self.enlargeImageCache()
        GoogleAuthService.configure()
        KakaoAuthService.configure()
        PushService.shared.start()
    }

    /// URLCache 를 키운다. 프로필 사진·게시글 이미지가 여기에 담긴다.
    ///
    /// iOS 기본값은 메모리 512KB / 디스크 10MB 다. 프로필 사진 한 장이 최대 2.8MB 라
    /// 네 장이면 캐시가 꽉 차고, 그 뒤로는 화면을 다시 열 때마다 다시 받는다 —
    /// "봤던 화면인데 또 로딩되는" 체감의 원인이다.
    ///
    /// 자산은 키가 곧 내용이라(같은 키면 파일이 안 바뀐다) 오래 들고 있어도 상해가 없다.
    private static func enlargeImageCache() {
        URLCache.shared = URLCache(
            memoryCapacity: 50 * 1024 * 1024,
            diskCapacity: 300 * 1024 * 1024
        )
    }

    var body: some Scene {
        WindowGroup {
            AppRootView(authManager: authManager)
                .environment(\.locale, Locale(identifier: preferredLocale))
                .onOpenURL { url in
                    if AuthApi.isKakaoTalkLoginUrl(url) {
                        _ = AuthController.handleOpenUrl(url: url)
                    } else {
                        GIDSignIn.sharedInstance.handle(url)
                    }
                }
        }
    }
}

private struct AppRootView: View {
    @Bindable var authManager: AuthManager
    @ObservedObject private var morningInbox = MorningCallInbox.shared
    /// 서버 설정을 받은 뒤 결정된다. 구버전 차단은 로그인보다 앞선다.
    @State private var updateRequired = false

    /// 실제 메인 앱까지 모든 게이트를 통과한 뒤에만 OS 푸시 권한을 묻는다.
    /// 마케팅 동의와 OS 알림 권한은 서로 다른 선택이므로 로그인 직후에는 요청하지 않는다.
    /// 첫 실행 접근권한 안내를 이 기기에서 이미 보여 줬는가.
    @AppStorage(PermissionNotice.shownKey) private var permissionNoticeShown = false

    private var mayRequestPushPermission: Bool {
        #if DEBUG
        if debugScreen != nil { return false }
        #endif
        return !updateRequired
            && authManager.canAccessApp
            && !authManager.isConsentLoading
            && !authManager.needsTermsConsent
            && !authManager.needsProfileSetup
    }

    /// 첫 실행 접근권한 안내를 띄울 수 있는가. **로그인 전, 앱을 처음 연 순간**부터 띄운다 —
    /// 서비스를 시작할 때 한 번 알리고 묻는다. 강제 업데이트 화면 위에는 띄우지 않는다.
    /// 알림 권한은 로그인 전에 받아도 된다: 로그인하면 토큰을 다시 보낸다(PushTokenAPI.resend).
    private var mayShowPermissionNotice: Bool {
        #if DEBUG
        if debugScreen != nil { return false }
        #endif
        return !updateRequired && !permissionNoticeShown && morningInbox.pending == nil
    }

    #if DEBUG
    /// 디자인 검수 때 로그인·통화를 전부 거치지 않고 실제 화면을 여는 입구.
    /// `simctl launch` 환경변수로만 켜지므로 Release 사용자에게는 존재하지 않는다.
    private var debugScreen: String? {
        ProcessInfo.processInfo.environment["DOKILABS_DEBUG_SCREEN"]
    }
    #endif

    var body: some View {
        Group {
            #if DEBUG
            if debugScreen == "call-confession-success" {
                DebugCallConfessionSuccessScreen()
            } else if debugScreen == "call-stage-success" {
                DebugCallStageSuccessScreen()
            } else if debugScreen == "call-final-stage-success" {
                DebugFinalStageSuccessScreen()
            } else if debugScreen == "stage-unlock-concepts" {
                DebugStageUnlockConceptsScreen()
            } else if debugScreen == "relationship-stage" {
                DebugRelationshipStageScreen()
            } else if debugScreen == "photo-chat" {
                DebugPhotoChatScreen(key: PhotoChatSamples.launchKey)
            } else if let screen = debugScreen, screen.hasPrefix("photo-chat-cover-") {
                DebugPhotoChatCoverScreen(key: String(screen.dropFirst("photo-chat-cover-".count)))
            } else if let screen = debugScreen, screen.hasPrefix("photo-chat-") {
                DebugPhotoChatScreen(key: String(screen.dropFirst("photo-chat-".count)))
            } else {
                normalRoot
            }
            #else
            normalRoot
            #endif
        }
        .environment(authManager)
        .fullScreenCover(isPresented: Binding(
            get: { morningInbox.pending != nil && mayRequestPushPermission && authManager.isAuthenticated },
            set: { if !$0 { morningInbox.dismiss() } }
        )) {
            if let notification = morningInbox.pending {
                MorningCallIncomingView(notification: notification, onClose: { morningInbox.dismiss(completed: $0) })
                    .environment(authManager)
            }
        }
        .task(id: authManager.currentMember?.id) {
            if authManager.isAuthenticated {
                await PushTokenAPI.resend()
                await MorningCallStore.shared.refresh()
                // 로그인 전이라 못 보낸 인앱결제 거래가 있으면 지금 보낸다.
                await CreditPurchaseStore.shared.resendUnfinished()
            }
            else { MorningCallStore.shared.reset() }
        }
        .animation(.easeInOut(duration: 0.2), value: authManager.canAccessApp)
        .animation(.easeInOut(duration: 0.2), value: authManager.needsTermsConsent)
        // 처음 한 번은 앱을 연 순간(로그인 전) 접근권한 안내(PermissionNoticeView)가
        // 필수/선택과 이유를 알린 뒤 마이크·알림을 묻는다. 안내를 이미 본 기기는 앱에
        // 들어온 순간 예전처럼 알림만 확인한다.
        .onAppear {
            if mayRequestPushPermission, permissionNoticeShown { PushService.shared.requestPermissionIfNeeded() }
        }
        .onChange(of: mayRequestPushPermission) { _, mayRequest in
            if mayRequest, permissionNoticeShown { PushService.shared.requestPermissionIfNeeded() }
        }
        .fullScreenCover(isPresented: Binding(
            get: { mayShowPermissionNotice },
            set: { _ in }
        )) {
            PermissionNoticeView { permissionNoticeShown = true }
        }
        .onChange(of: authManager.isAuthenticated) { _, isAuthenticated in
            if isAuthenticated { Task { await LocaleStore.syncWithServer() } }
        }
        .onReceive(NotificationCenter.default.publisher(for: .memberSessionExpired)) { _ in
            // 저장소에서 세션이 만료됐는데 MY 만 이전 회원으로 남아 있는 상태를 막는다.
            authManager.signOut()
        }
        .task {
            #if DEBUG
            guard debugScreen == nil else { return }
            // 시뮬레이터에서 인증 저장소를 앱 단위로 복구할 때만 사용하는 명시적 훅.
            // 일반 실행과 Release 빌드에서는 절대 동작하지 않는다.
            if ProcessInfo.processInfo.environment["DOKILABS_RESET_SESSION"] == "1" {
                authManager.signOut()
            }
            #endif
            // 부트스트랩과 서버 동의 조회 순서를 고정한다. 서로 다른 .task 에 두면
            // 조회가 먼저 끝나 기존 로그인 세션이 영원히 로딩 상태로 남을 수 있다.
            authManager.bootstrap()
            // 인앱결제 거래를 앱 시작부터 듣는다. 결제 화면을 열지 않아도 Ask to Buy 승인·
            // 끊긴 결제가 들어오므로 원격 스위치와 무관하게 켠다.
            CreditPurchaseStore.shared.start()
            if authManager.isAuthenticated { await LocaleStore.syncWithServer() }
            // 서버 운영 설정(약관·가격·게임 규칙·최소 버전)이 원본이다. 받아 온 뒤
            // 구버전 차단과 재동의 게이트를 한 번에 판정한다.
            async let config: Void = RemoteConfig.refresh()
            await TermsCache.shared.refresh()
            await config
            updateRequired = ForceUpdateView.isUpdateRequired
            await authManager.refreshTermsConsentGate()
        }
    }

    @ViewBuilder
    private var normalRoot: some View {
        if updateRequired {
            ForceUpdateView()
        } else if authManager.isConsentLoading {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(AppTheme.background)
        } else if authManager.needsProfileSetup {
            // 연령 확인을 먼저 마쳐 미성년자가 약관 동의 단계로 넘어가지 않게 한다.
            ProfileSetupView()
        } else if authManager.needsTermsConsent {
            // 프로필 확인은 끝났지만 필수 약관 동의 전 — 앱 진입을 막는다.
            TermsConsentView()
        } else if authManager.canAccessApp {
            ContentView()
        } else {
            LoginView()
        }
    }
}

#if DEBUG
/// 성공 뒤 프로필에 반영되는 실제 3단계 관계도 화면.
private struct DebugRelationshipStageScreen: View {
    private let character = Character(
        id: "2",
        name: "이서연",
        handle: "seoyeon",
        desc: "필름 카메라로 순간을 기록해요.",
        followers: "",
        posts: 0,
        online: true,
        hue: 0.94
    )

    var body: some View {
        ProfileView(
            character: character,
            onBack: {},
            onChat: {},
            onVideoCall: {},
            onProfile: { _ in }
        )
    }
}
#endif

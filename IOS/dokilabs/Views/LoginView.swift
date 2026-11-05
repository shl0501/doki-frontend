import SwiftUI
import AuthenticationServices

struct LoginView: View {
    @Environment(AuthManager.self) private var authManager
    @State private var presenter: UIViewController?
    @State private var showsErrorAlert = false
    @State private var appleSignInCoordinator = AppleSignInCoordinator()
    @State private var isAppleAuthorizationInProgress = false
    @State private var presentedDocument: TermsDocument?
    // 게스트도 연령을 먼저 묻는다. 회원 가입의 "만 16세 이상" 동의와 같은 기준이다(Android 와 같은 문구).
    @State private var asksGuestAge = false
    @State private var showsGuestAgeBlocked = false

    var body: some View {
        ZStack {
            backgroundLayer

            GeometryReader { geometry in
                ScrollView {
                    VStack(spacing: 0) {
                        Spacer()

                        brand
                            .padding(.bottom, 28)

                        guestButton

                        Text(LocaleStore.text("가입 없이 캐릭터와 공개 쇼츠를 둘러보세요"))
                            .font(.app(14))
                            .foregroundStyle(.white.opacity(0.85))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 24)
                            .padding(.top, 10)
                            .padding(.bottom, 24)

                        VStack(spacing: 12) {
                            kakaoButton
                            googleButton
                            appleButton
                        }
                        .padding(.horizontal, 24)

                        termsNotice
                            .padding(.horizontal, 44)
                            .padding(.top, 14)

                        Spacer()
                            .frame(height: 20)
                    }
                    .frame(maxWidth: 480)
                    .frame(minHeight: geometry.size.height)
                    .frame(maxWidth: .infinity)
                }.scrollIndicators(.hidden)
            }

            if authManager.isLoading {
                loadingOverlay
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
        .background {
            GoogleSignInAnchor(viewController: $presenter)
        }
        // initial: 세션 만료로 로그아웃되며 넘어온 메시지는 이 화면이 뜨기 전에 이미 들어 있다.
        .onChange(of: authManager.errorMessage, initial: true) { _, message in
            showsErrorAlert = message != nil
        }
        .sheet(item: $presentedDocument) { document in
            TermsDocumentView(document: document)
        }
        .alert(LocaleStore.text("로그인 실패"), isPresented: $showsErrorAlert) {
            Button("확인", role: .cancel) {
                authManager.clearLoginError()
            }
        } message: {
            Text(authManager.errorMessage ?? "")
        }
        .alert("만 16세 이상인가요?", isPresented: $asksGuestAge) {
            Button("예, 만 16세 이상이에요") {
                authManager.continueAsGuest()
            }
            Button("아니요", role: .cancel) {
                showsGuestAgeBlocked = true
            }
        } message: {
            Text("PING 은 만 16세 이상만 이용할 수 있어요.")
        }
        .alert("만 16세 미만은 PING 을 이용할 수 없어요.", isPresented: $showsGuestAgeBlocked) {
            Button("확인", role: .cancel) {}
        }
    }

    // MARK: - Background

    private var backgroundLayer: some View {
        ZStack {
            LoopingVideoPlayerView(
                resourceName: AppMedia.loginBackgroundVideo,
                isMuted: true
            )
            .ignoresSafeArea()

            LinearGradient(
                // 영상은 정지 사진보다 시선을 끌어서 글씨가 묻힌다. 중간을 살짝 더 눌렀다.
                colors: [
                    .black.opacity(0.4),
                    .black.opacity(0.15),
                    .black.opacity(0.6),
                    .black.opacity(0.94),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        }
    }

    // MARK: - Brand

    private var brand: some View {
        VStack(spacing: 10) {
            Text(verbatim: "PING")
                .font(.app(40, weight: .bold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.3), radius: 12, y: 4)

            Text(RemoteConfig.string("copy.login_tagline", fallback: LocaleStore.text("AI 캐릭터와 나누는\n오늘의 특별한 순간")))
                .font(.app(16))
                .foregroundStyle(.white.opacity(0.9))
                .multilineTextAlignment(.center)
                .lineSpacing(5)
        }
    }

    // MARK: - Buttons

    private var kakaoButton: some View {
        Button {
            authManager.clearLoginError()
            Task { await authManager.signInWithKakao() }
        } label: {
            socialLabel(icon: "AuthKakao", title: "카카오로 계속하기", tint: .black.opacity(0.85))
                .background(Color(red: 254 / 255, green: 229 / 255, blue: 0), in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(authManager.isLoading || isAppleAuthorizationInProgress)
    }

    private var googleButton: some View {
        Button {
            authManager.clearLoginError()
            Task { await authManager.signInWithGoogle(presenting: presenter) }
        } label: {
            socialLabel(icon: "AuthGoogle", title: "Google로 계속하기", tint: .black.opacity(0.8))
                .background(.white, in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(authManager.isLoading || isAppleAuthorizationInProgress)
    }

    private var appleButton: some View {
        OfficialAppleLoginButton(enabled: !authManager.isLoading && !isAppleAuthorizationInProgress) {
            Task { await signInWithApple() }
        }
        .frame(height: 54)
        .overlay { Capsule().stroke(.white.opacity(0.3), lineWidth: 1).allowsHitTesting(false) }
    }

    private func socialLabel(icon: String, title: String, tint: Color) -> some View {
        HStack(spacing: 10) {
            if icon == "AuthKakao" || icon == "AuthGoogle" {
                Image(icon)
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 20, height: 20)
            } else {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
            }
            Text(LocalizedStringKey(title))
                .font(.app(15, weight: .semibold))
        }
        .foregroundStyle(tint)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .frame(minHeight: 54)
    }

    private var guestButton: some View {
        Button {
            asksGuestAge = true
        } label: {
            Text(LocaleStore.text("로그인 없이 둘러보기"))
                .font(.app(16, weight: .bold))
                .foregroundStyle(.black)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
                .frame(minHeight: 54)
                .background(.white, in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .disabled(authManager.isLoading || isAppleAuthorizationInProgress)
        .accessibilityIdentifier("login.browseWithoutAccount")
        .padding(.horizontal, 24)
    }

    private var termsNotice: some View {
        // 예전에는 문장 속 마크다운 링크였는데, 링크 히트 영역이 글자 크기뿐이라
        // HIG 최소 터치 크기(44pt)에 못 미쳤다. 문장과 링크 버튼을 분리한다.
        VStack(spacing: 0) {
            Text(LocaleStore.text("계속 진행하면 아래 약관에 동의하게 됩니다"))
                .font(.app(12))
                .foregroundStyle(.white.opacity(0.55))

            HStack(spacing: 2) {
                termsLink(LocaleStore.text("이용약관"), document: .termsOfService)
                Text("·")
                    .font(.app(12))
                    .foregroundStyle(.white.opacity(0.4))
                termsLink(LocaleStore.text("개인정보처리방침"), document: .privacyPolicy)
            }
        }
        .multilineTextAlignment(.center)
    }

    private func termsLink(_ title: String, document: TermsDocument) -> some View {
        Button {
            presentedDocument = document
        } label: {
            Text(LocalizedStringKey(title))
                .font(.app(12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
                .underline()
                .padding(.horizontal, 6)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var loadingOverlay: some View {
        ZStack {
            Color.black.opacity(0.35)
                .ignoresSafeArea()

            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.large)
                    .tint(.white)
                Text(LocaleStore.text("로그인 처리 중..."))
                    .font(.app(14, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .padding(24)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
            .environment(\.colorScheme, .dark)
        }
    }

    private func signInWithApple() async {
        guard !isAppleAuthorizationInProgress else { return }
        isAppleAuthorizationInProgress = true
        defer { isAppleAuthorizationInProgress = false }
        authManager.clearLoginError()

        do {
            let idToken = try await appleSignInCoordinator.signIn(presenting: presenter)
            await authManager.signInWithApple(idToken: idToken)
        } catch {
            if AppleAuthService.isCancellation(error) || AppleAuthService.isRequestInProgress(error) {
                return
            }
            authManager.errorMessage = AppleAuthService.userFacingMessage(for: error)
        }
    }
}

#Preview {
    LoginView()
        .environment(AuthManager())
}

/// Apple supplies the logo, localized label and spacing; authentication keeps its existing coordinator.
private struct OfficialAppleLoginButton: UIViewRepresentable {
    var enabled: Bool
    var action: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(action: action) }

    func makeUIView(context: Context) -> ASAuthorizationAppleIDButton {
        let button = ASAuthorizationAppleIDButton(type: .continue, style: .black)
        button.cornerRadius = 27
        button.addTarget(context.coordinator, action: #selector(Coordinator.pressed), for: .touchUpInside)
        return button
    }

    func updateUIView(_ button: ASAuthorizationAppleIDButton, context: Context) {
        context.coordinator.action = action
        button.isEnabled = enabled
        button.alpha = enabled ? 1 : 0.6
    }

    final class Coordinator: NSObject {
        var action: () -> Void
        init(action: @escaping () -> Void) { self.action = action }
        @objc func pressed() { action() }
    }
}

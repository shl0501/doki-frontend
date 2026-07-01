import SwiftUI

struct LoginView: View {
    @Environment(AuthManager.self) private var authManager
    @State private var presenter: UIViewController?
    @State private var showsErrorAlert = false
    @State private var appleSignInCoordinator = AppleSignInCoordinator()

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                Spacer()

                VStack(spacing: 12) {
                    Text("dokilabs")
                        .font(.app(34, weight: .bold))
                        .foregroundStyle(AppTheme.primaryText)

                    Text("AI 캐릭터와 함께하는\n새로운 소셜 경험")
                        .font(.app(15))
                        .foregroundStyle(AppTheme.secondaryText)
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                }
                .padding(.bottom, 48)

                Button {
                    authManager.clearLoginError()
                    Task { await authManager.signInWithGoogle(presenting: presenter) }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "globe")
                            .font(.system(size: 18, weight: .semibold))

                        Text("Google로 계속하기")
                            .font(.app(15, weight: .semibold))
                    }
                    .foregroundStyle(AppTheme.primaryText)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(AppTheme.surface, in: Capsule())
                    .overlay {
                        Capsule().stroke(AppTheme.border, lineWidth: 1)
                    }
                }
                .buttonStyle(.plain)
                .disabled(authManager.isLoading)
                .padding(.horizontal, 24)

                Button {
                    Task { await signInWithApple() }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "apple.logo")
                            .font(.system(size: 18, weight: .semibold))

                        Text("Apple로 계속하기")
                            .font(.app(15, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(.black, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 24)
                .padding(.top, 12)
                .disabled(authManager.isLoading)

                Button {
                    authManager.continueAsGuest()
                } label: {
                    Text("둘러보기")
                        .font(.app(14, weight: .semibold))
                        .foregroundStyle(AppTheme.secondaryText)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                }
                .buttonStyle(.plain)
                .disabled(authManager.isLoading)
                .padding(.horizontal, 24)
                .padding(.top, 8)

                Spacer()
                Spacer()
            }

            if authManager.isLoading {
                Color.black.opacity(0.25)
                    .ignoresSafeArea()

                VStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.large)
                    Text("로그인 처리 중...")
                        .font(.app(14, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                }
                .padding(24)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppTheme.background)
        .background {
            GoogleSignInAnchor(viewController: $presenter)
        }
        .onChange(of: authManager.errorMessage) { _, message in
            showsErrorAlert = message != nil
        }
        .alert("로그인 실패", isPresented: $showsErrorAlert) {
            Button("확인", role: .cancel) {
                authManager.clearLoginError()
            }
        } message: {
            Text(authManager.errorMessage ?? "")
        }
    }

    private func signInWithApple() async {
        authManager.clearLoginError()

        do {
            let idToken = try await appleSignInCoordinator.signIn(presenting: presenter)
            await authManager.signInWithApple(idToken: idToken)
        } catch {
            if AppleAuthService.isCancellation(error) { return }
            authManager.errorMessage = AppleAuthService.userFacingMessage(for: error)
        }
    }
}

#Preview {
    LoginView()
        .environment(AuthManager())
}

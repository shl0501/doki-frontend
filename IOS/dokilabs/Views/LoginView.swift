import SwiftUI

struct LoginView: View {
    @Environment(AuthManager.self) private var authManager
    @State private var presenter: UIViewController?
    @State private var showsErrorAlert = false

    var body: some View {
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
                Task { await authManager.signInWithGoogle(presenting: presenter) }
            } label: {
                HStack(spacing: 10) {
                    if authManager.isLoading {
                        ProgressView()
                            .tint(AppTheme.primaryText)
                    } else {
                        Image(systemName: "globe")
                            .font(.system(size: 18, weight: .semibold))
                    }

                    Text(authManager.isLoading ? "로그인 중..." : "Google로 계속하기")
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

            Spacer()
            Spacer()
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
            Button("확인", role: .cancel) {}
        } message: {
            Text(authManager.errorMessage ?? "")
        }
    }
}

#Preview {
    LoginView()
        .environment(AuthManager())
}

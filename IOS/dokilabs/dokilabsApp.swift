import GoogleSignIn
import KakaoSDKAuth
import SwiftUI

@main
struct dokilabsApp: App {
    @State private var authManager = AuthManager()

    init() {
        GoogleAuthService.configure()
        KakaoAuthService.configure()
    }

    var body: some Scene {
        WindowGroup {
            AppRootView(authManager: authManager)
                .onOpenURL { url in
                    if AuthApi.isKakaoTalkLoginUrl(url) {
                        _ = AuthController.handleOpenUrl(url: url)
                    } else {
                        GIDSignIn.sharedInstance.handle(url)
                    }
                }
                .task {
                    authManager.bootstrap()
                }
        }
    }
}

private struct AppRootView: View {
    @Bindable var authManager: AuthManager

    var body: some View {
        Group {
            if authManager.canAccessApp {
                ContentView()
            } else {
                LoginView()
            }
        }
        .environment(authManager)
        .animation(.easeInOut(duration: 0.2), value: authManager.canAccessApp)
    }
}

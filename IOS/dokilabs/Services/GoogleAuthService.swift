import GoogleSignIn
import UIKit

enum GoogleAuthError: LocalizedError {
    case noPresenter
    case noIDToken
    case cancelled

    var errorDescription: String? {
        switch self {
        case .noPresenter:
            return "로그인 화면을 열 수 없습니다. 앱을 다시 실행해 주세요."
        case .noIDToken:
            return "Google 로그인 토큰을 받지 못했습니다."
        case .cancelled:
            return "로그인이 취소되었습니다."
        }
    }
}

enum GoogleAuthService {
    static func configure() {
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: AppConfig.googleIOSClientID)
    }

    static func signOut() {
        configure()
        GIDSignIn.sharedInstance.signOut()
    }

    @MainActor
    static func signIn(presenting viewController: UIViewController) async throws -> String {
        configure()

        if GIDSignIn.sharedInstance.hasPreviousSignIn() {
            do {
                let user = try await GIDSignIn.sharedInstance.restorePreviousSignIn()
                if let idToken = user.idToken?.tokenString {
                    return idToken
                }
            } catch {
                // 이전 세션 복원 실패 시 아래에서 새 로그인 진행
            }
        }

        do {
            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: viewController)
            guard let idToken = result.user.idToken?.tokenString else {
                throw GoogleAuthError.noIDToken
            }
            return idToken
        } catch {
            let nsError = error as NSError
            if nsError.domain == GIDSignInError.errorDomain,
               nsError.code == GIDSignInError.canceled.rawValue {
                throw GoogleAuthError.cancelled
            }
            throw error
        }
    }
}

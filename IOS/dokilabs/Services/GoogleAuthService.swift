import GoogleSignIn
import UIKit

enum GoogleAuthError: LocalizedError {
    case noPresenter
    case noIDToken
    case cancelled
    case signInFailed(String)

    var errorDescription: String? {
        switch self {
        case .noPresenter:
            return "로그인 화면을 열 수 없습니다. 앱을 다시 실행해 주세요."
        case .noIDToken:
            return "Google 로그인 토큰을 받지 못했습니다."
        case .cancelled:
            return "로그인이 취소되었습니다."
        case .signInFailed(let message):
            return message
        }
    }
}

enum GoogleAuthService {
    @MainActor
    static func presentingViewController(preferred: UIViewController?) -> UIViewController? {
        if let preferred, preferred.view.window != nil {
            return UIViewController.topMost(from: preferred)
        }
        return UIViewController.keyWindowRoot()
    }

    static func userFacingMessage(for error: Error) -> String {
        if let googleError = error as? GoogleAuthError {
            return googleError.localizedDescription ?? "Google 로그인에 실패했습니다."
        }

        let nsError = error as NSError
        if nsError.domain == GIDSignInError.errorDomain,
           nsError.code == GIDSignInError.canceled.rawValue {
            return GoogleAuthError.cancelled.localizedDescription ?? "로그인이 취소되었습니다."
        }

        return nsError.localizedDescription
    }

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
        AuthLog.info("Google SDK signIn start")

        if GIDSignIn.sharedInstance.hasPreviousSignIn() {
            AuthLog.info("Google SDK: restoring previous sign-in")
            do {
                let user = try await GIDSignIn.sharedInstance.restorePreviousSignIn()
                let refreshedUser = try await user.refreshTokensIfNeeded()
                if let idToken = refreshedUser.idToken?.tokenString {
                    AuthLog.info("Google SDK: restored token | \(AuthLog.tokenFingerprint(idToken))")
                    return idToken
                }
                AuthLog.warning("Google SDK: restored session but no id token")
            } catch {
                AuthLog.warning("Google SDK: restore failed, signing out | \(error.localizedDescription)")
                GIDSignIn.sharedInstance.signOut()
            }
        }

        do {
            AuthLog.info("Google SDK: presenting sign-in UI")
            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: viewController)
            guard let idToken = result.user.idToken?.tokenString else {
                AuthLog.error("Google SDK: sign-in succeeded but id token missing")
                throw GoogleAuthError.noIDToken
            }
            AuthLog.info("Google SDK: sign-in success | \(AuthLog.tokenFingerprint(idToken))")
            return idToken
        } catch {
            let nsError = error as NSError
            if nsError.domain == GIDSignInError.errorDomain,
               nsError.code == GIDSignInError.canceled.rawValue {
                throw GoogleAuthError.cancelled
            }
            throw GoogleAuthError.signInFailed(GoogleAuthService.userFacingMessage(for: error))
        }
    }
}

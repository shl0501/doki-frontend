import Foundation
import Observation
import UIKit

@MainActor
@Observable
final class AuthManager {
    private(set) var isAuthenticated = false
    private(set) var isLoading = false
    private(set) var currentMember: AuthMember?
    private(set) var isNewUser = false
    var errorMessage: String?

    func bootstrap() {
        if let token = TokenStore.accessToken, !token.isEmpty {
            currentMember = TokenStore.member
            isNewUser = TokenStore.isNewUser
            isAuthenticated = true
        }
    }

    func signInWithGoogle(presenting viewController: UIViewController?) async {
        guard !isLoading else { return }

        guard let viewController else {
            errorMessage = GoogleAuthError.noPresenter.localizedDescription
            return
        }

        isLoading = true
        errorMessage = nil

        defer { isLoading = false }

        do {
            let idToken = try await GoogleAuthService.signIn(presenting: viewController)
            let session = try await AuthAPI.exchangeGoogleIDToken(idToken)
            TokenStore.save(session: session)
            currentMember = session.member
            isNewUser = session.isNewUser
            isAuthenticated = true
        } catch let error as GoogleAuthError {
            if case .cancelled = error { return }
            errorMessage = error.localizedDescription
        } catch let error as AuthAPIError {
            errorMessage = error.localizedDescription
        } catch {
            errorMessage = "로그인에 실패했습니다. 잠시 후 다시 시도해 주세요."
        }
    }

    func signOut() {
        GoogleAuthService.signOut()
        TokenStore.clear()
        currentMember = nil
        isNewUser = false
        isAuthenticated = false
        errorMessage = nil
    }
}

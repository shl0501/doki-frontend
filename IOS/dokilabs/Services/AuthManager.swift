import Foundation
import Observation
import UIKit

@MainActor
@Observable
final class AuthManager {
    private(set) var isAuthenticated = false
    private(set) var isGuest = false
    private(set) var isLoading = false
    private(set) var currentMember: AuthMember?
    private(set) var isNewUser = false
    var errorMessage: String?

    var canAccessApp: Bool {
        isAuthenticated || isGuest
    }

    func bootstrap() {
        if let token = TokenStore.accessToken, !token.isEmpty {
            currentMember = TokenStore.member
            isNewUser = TokenStore.isNewUser
            isAuthenticated = true
            isGuest = false
        } else if TokenStore.isGuest {
            isGuest = true
            // 이전 실행에서 게스트로 들어왔지만 토큰이 없는 경우(구버전) 보충한다.
            Task { await ensureGuestSession() }
        }
    }

    func continueAsGuest() {
        errorMessage = nil
        isGuest = true
        isAuthenticated = false
        currentMember = nil
        isNewUser = false
        TokenStore.isGuest = true
        // 대화 목록·이력 API 는 토큰이 없으면 401 이라 게스트도 세션을 발급받는다.
        Task { await ensureGuestSession() }
    }

    /// 게스트 토큰이 없으면 발급받아 저장한다. 실패해도 앱 진입은 막지 않는다.
    func ensureGuestSession() async {
        await GuestSession.ensure()
    }

    func clearLoginError() {
        errorMessage = nil
    }

    func signInWithApple(idToken: String) async {
        AuthLog.info("Apple sign-in: received id token | \(AuthLog.tokenFingerprint(idToken))")
        isLoading = true
        errorMessage = nil

        defer { isLoading = false }

        do {
            let session = try await AuthAPI.exchangeAppleIDToken(idToken)
            TokenStore.save(session: session)
            currentMember = session.member
            isNewUser = session.isNewUser
            isAuthenticated = true
            isGuest = false
            AuthLog.info("Apple sign-in: success | memberId=\(session.member.id)")
        } catch let error as AppleAuthError {
            if case .cancelled = error { return }
            AuthLog.error("Apple sign-in: AppleAuthError | \(error.localizedDescription)")
            errorMessage = error.localizedDescription
        } catch let error as AuthAPIError {
            AuthLog.error("Apple sign-in: AuthAPIError | \(error.localizedDescription)")
            errorMessage = error.localizedDescription
        } catch {
            AuthLog.error("Apple sign-in: unknown error | \(error.localizedDescription)")
            errorMessage = "로그인에 실패했습니다. 잠시 후 다시 시도해 주세요."
        }
    }

    func signInWithGoogle(presenting viewController: UIViewController?) async {
        guard !isLoading else {
            AuthLog.warning("Google sign-in skipped: already loading")
            return
        }

        let presenter = GoogleAuthService.presentingViewController(preferred: viewController)
        guard let presenter else {
            AuthLog.error("Google sign-in: no presenter")
            errorMessage = GoogleAuthError.noPresenter.localizedDescription
            return
        }

        AuthLog.info("Google sign-in: presenter ready | \(String(describing: type(of: presenter)))")
        isLoading = true
        errorMessage = nil

        defer { isLoading = false }

        do {
            let idToken = try await GoogleAuthService.signIn(presenting: presenter)
            AuthLog.info("Google sign-in: SDK returned token | \(AuthLog.tokenFingerprint(idToken))")
            let session = try await AuthAPI.exchangeGoogleIDToken(idToken)
            TokenStore.save(session: session)
            currentMember = session.member
            isNewUser = session.isNewUser
            isAuthenticated = true
            isGuest = false
            AuthLog.info("Google sign-in: success | memberId=\(session.member.id)")
        } catch let error as GoogleAuthError {
            if case .cancelled = error { return }
            AuthLog.error("Google sign-in: GoogleAuthError | \(error.localizedDescription)")
            errorMessage = error.localizedDescription
        } catch let error as AuthAPIError {
            AuthLog.error("Google sign-in: AuthAPIError | \(error.localizedDescription)")
            errorMessage = error.localizedDescription
        } catch {
            AuthLog.error("Google sign-in: unknown error | \(error.localizedDescription)")
            errorMessage = GoogleAuthService.userFacingMessage(for: error)
        }
    }

    func signInWithKakao() async {
        guard !isLoading else {
            AuthLog.warning("Kakao sign-in skipped: already loading")
            return
        }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let accessToken = try await KakaoAuthService.signIn()
            AuthLog.info("Kakao sign-in: SDK returned token | \(AuthLog.tokenFingerprint(accessToken))")
            let session = try await AuthAPI.exchangeKakaoToken(accessToken)
            TokenStore.save(session: session)
            currentMember = session.member
            isNewUser = session.isNewUser
            isAuthenticated = true
            isGuest = false
            AuthLog.info("Kakao sign-in: success | memberId=\(session.member.id)")
        } catch let error as KakaoAuthError {
            if case .cancelled = error { return }
            AuthLog.error("Kakao sign-in: KakaoAuthError | \(error.localizedDescription)")
            errorMessage = error.localizedDescription
        } catch let error as AuthAPIError {
            AuthLog.error("Kakao sign-in: AuthAPIError | \(error.localizedDescription)")
            errorMessage = error.localizedDescription
        } catch {
            AuthLog.error("Kakao sign-in: unknown error | \(error.localizedDescription)")
            errorMessage = "로그인에 실패했습니다. 잠시 후 다시 시도해 주세요."
        }
    }

    func signOut() {
        GoogleAuthService.signOut()
        TokenStore.clear()
        currentMember = nil
        isNewUser = false
        isAuthenticated = false
        isGuest = false
        errorMessage = nil
    }
}

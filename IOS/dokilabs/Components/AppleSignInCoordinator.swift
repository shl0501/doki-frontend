import AuthenticationServices
import UIKit

@MainActor
final class AppleSignInCoordinator: NSObject {
    private var continuation: CheckedContinuation<String, Error>?
    private var authController: ASAuthorizationController?
    private weak var presentingViewController: UIViewController?

    func signIn(presenting viewController: UIViewController?) async throws -> String {
        guard continuation == nil else {
            // Apple 인증 시트가 올라오는 짧은 사이에 버튼이 두 번 눌릴 수 있다.
            // 서명 설정 오류가 아니므로 별도 진행 중 상태로 조용히 무시한다.
            throw AppleAuthError.requestInProgress
        }

        presentingViewController = viewController ?? UIViewController.keyWindowRoot()
        AuthLog.info("Apple SDK: authorization request start")

        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation

            let nonce = AppleAuthService.makeNonce()
            let provider = ASAuthorizationAppleIDProvider()
            let request = provider.createRequest()
            request.requestedScopes = [.fullName, .email]
            request.nonce = AppleAuthService.hashedNonce(nonce)

            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = self
            controller.presentationContextProvider = self
            authController = controller
            controller.performRequests()
        }
    }

    private func finish(with result: Result<String, Error>) {
        authController = nil
        presentingViewController = nil
        continuation?.resume(with: result)
        continuation = nil
    }
}

extension AppleSignInCoordinator: ASAuthorizationControllerDelegate {
    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        do {
            let idToken = try AppleAuthService.identityToken(from: authorization)
            AuthLog.info("Apple SDK: authorization success | \(AuthLog.tokenFingerprint(idToken))")
            finish(with: .success(idToken))
        } catch {
            AuthLog.error("Apple SDK: token extraction failed | \(error.localizedDescription)")
            finish(with: .failure(error))
        }
    }

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithError error: Error
    ) {
        AuthLog.error("Apple SDK: authorization failed | \(AppleAuthService.userFacingMessage(for: error))")
        finish(with: .failure(error))
    }
}

extension AppleSignInCoordinator: ASAuthorizationControllerPresentationContextProviding {
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        if let window = presentingViewController?.view.window {
            return window
        }

        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = scene.windows.first(where: \.isKeyWindow) ?? scene.windows.first {
            return window
        }

        AuthLog.error("Apple SDK: no presentation anchor")
        return ASPresentationAnchor()
    }
}

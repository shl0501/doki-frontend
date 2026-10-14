import AuthenticationServices
import CryptoKit
import Foundation

enum AppleAuthError: LocalizedError {
    case noIdentityToken
    case cancelled
    case requestInProgress

    var errorDescription: String? {
        switch self {
        case .noIdentityToken:
            return LocaleStore.text("Apple 로그인 토큰을 받지 못했습니다.")
        case .cancelled:
            return LocaleStore.text("로그인이 취소되었습니다.")
        case .requestInProgress:
            return LocaleStore.text("Apple 로그인이 이미 진행 중입니다.")
        }
    }
}

enum AppleAuthService {
    private static let authKitErrorDomain = "AKAuthenticationError"

    static func makeNonce() -> String {
        randomNonceString()
    }

    static func hashedNonce(_ nonce: String) -> String {
        sha256(nonce)
    }

    static func identityToken(from authorization: ASAuthorization) throws -> String {
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
              let tokenData = credential.identityToken,
              let idToken = String(data: tokenData, encoding: .utf8)
        else {
            throw AppleAuthError.noIdentityToken
        }
        return idToken
    }

    static func isCancellation(_ error: Error) -> Bool {
        let nsError = error as NSError

        if containsAuthKitError(in: nsError) {
            return false
        }

        return nsError.domain == ASAuthorizationError.errorDomain
            && nsError.code == ASAuthorizationError.canceled.rawValue
    }

    static func isRequestInProgress(_ error: Error) -> Bool {
        guard let error = error as? AppleAuthError else { return false }
        if case .requestInProgress = error { return true }
        return false
    }

    static func userFacingMessage(for error: Error) -> String {
        if let message = authKitMessage(for: error) {
            return message
        }

        if isCancellation(error) {
            return AppleAuthError.cancelled.localizedDescription ?? LocaleStore.text("로그인이 취소되었습니다.")
        }

        let nsError = error as NSError
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError,
           let message = authKitMessage(for: underlying) {
            return message
        }

        guard nsError.domain == ASAuthorizationError.errorDomain,
              let code = ASAuthorizationError.Code(rawValue: nsError.code)
        else {
            return error.localizedDescription
        }

        switch code {
        case .failed:
            return "Apple 로그인에 실패했습니다. Xcode 서명 팀과 Sign in with Apple 설정을 확인해 주세요."
        case .invalidResponse:
            return LocaleStore.text("Apple 로그인 응답이 올바르지 않습니다.")
        case .notHandled:
            return LocaleStore.text("Apple 로그인을 처리할 수 없습니다.")
        case .unknown:
            return "Apple 로그인 중 오류가 발생했습니다. 시뮬레이터 설정 → Apple 계정 로그인을 확인하거나 실기기에서 시도해 주세요."
        case .canceled:
            return AppleAuthError.cancelled.localizedDescription ?? LocaleStore.text("로그인이 취소되었습니다.")
        @unknown default:
            return LocaleStore.text("Apple 로그인에 실패했습니다.")
        }
    }

    private static func containsAuthKitError(in error: NSError) -> Bool {
        if error.domain == authKitErrorDomain {
            return true
        }

        if let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError {
            return containsAuthKitError(in: underlying)
        }

        return false
    }

    private static func authKitMessage(for error: Error) -> String? {
        let nsError = error as NSError
        guard nsError.domain == authKitErrorDomain else { return nil }

        switch nsError.code {
        case -7022:
            return """
            Apple 로그인 계정 설정 문제입니다.
            시뮬레이터 설정 → Apple 계정에 로그인되어 있는지 확인하고, 샌드박스 테스트 계정이 아닌 일반 Apple ID로 시도해 주세요.
            """
        case -7026:
            return """
            Apple 로그인 앱 설정 문제입니다.
            developer.apple.com에서 App ID(com.dokilabs.dokilabs)에 Sign in with Apple을 켜고, Xcode → Signing & Capabilities에서 Team을 선택해 주세요.
            """
        case -7003:
            return """
            Apple 인증이 완료되지 않았습니다.
            시뮬레이터에서는 Sign in with Apple이 불안정할 수 있습니다. 실기기에서 테스트해 보세요.
            """
        default:
            return "Apple 인증 오류(\(nsError.code)). Xcode 서명·Sign in with Apple 설정과 시뮬레이터 Apple 계정을 확인해 주세요."
        }
    }

    private static func randomNonceString(length: Int = 32) -> String {
        precondition(length > 0)
        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var result = ""
        var remaining = length

        while remaining > 0 {
            var random: UInt8 = 0
            let status = SecRandomCopyBytes(kSecRandomDefault, 1, &random)
            if status != errSecSuccess {
                fatalError("Unable to generate nonce. SecRandomCopyBytes failed with OSStatus \(status)")
            }

            if random < charset.count {
                result.append(charset[Int(random)])
                remaining -= 1
            }
        }

        return result
    }

    private static func sha256(_ input: String) -> String {
        let inputData = Data(input.utf8)
        let hashed = SHA256.hash(data: inputData)
        return hashed.compactMap { String(format: "%02x", $0) }.joined()
    }
}

import KakaoSDKAuth
import KakaoSDKCommon
import KakaoSDKUser
import UIKit

enum KakaoAuthError: LocalizedError {
    case notConfigured
    case cancelled
    case noToken
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "카카오 앱 키가 설정되지 않았습니다. Config/Secrets.xcconfig 의 KAKAO_NATIVE_APP_KEY 를 확인해 주세요."
        case .cancelled:
            return LocaleStore.text("로그인이 취소되었습니다.")
        case .noToken:
            return LocaleStore.text("카카오 로그인 토큰을 받지 못했습니다.")
        case .failed(let message):
            return message
        }
    }
}

enum KakaoAuthService {
    /// 앱 시작 시 1회 호출. 키가 없으면 조용히 건너뜀.
    static func configure() {
        guard let appKey = AppConfig.kakaoNativeAppKey else {
            AuthLog.warning("Kakao SDK: native app key not configured, skipping initSDK")
            return
        }
        KakaoSDK.initSDK(appKey: appKey)
    }

    /// 카카오톡 앱이 있으면 톡으로, 없으면 카카오계정으로 로그인. accessToken 문자열 반환.
    @MainActor
    static func signIn() async throws -> String {
        guard AppConfig.kakaoNativeAppKey != nil else {
            throw KakaoAuthError.notConfigured
        }

        AuthLog.info("Kakao SDK signIn start")

        let token: OAuthToken
        if UserApi.isKakaoTalkLoginAvailable() {
            AuthLog.info("Kakao SDK: login with KakaoTalk app")
            token = try await login { completion in
                UserApi.shared.loginWithKakaoTalk(completion: completion)
            }
        } else {
            AuthLog.info("Kakao SDK: login with Kakao account (web)")
            token = try await login { completion in
                UserApi.shared.loginWithKakaoAccount(completion: completion)
            }
        }

        let accessToken = token.accessToken
        guard !accessToken.isEmpty else {
            throw KakaoAuthError.noToken
        }
        AuthLog.info("Kakao SDK: sign-in success | \(AuthLog.tokenFingerprint(accessToken))")
        return accessToken
    }

    @MainActor
    private static func login(
        _ perform: (@escaping (OAuthToken?, Error?) -> Void) -> Void
    ) async throws -> OAuthToken {
        try await withCheckedThrowingContinuation { continuation in
            perform { token, error in
                if let error {
                    continuation.resume(throwing: mapError(error))
                } else if let token {
                    continuation.resume(returning: token)
                } else {
                    continuation.resume(throwing: KakaoAuthError.noToken)
                }
            }
        }
    }

    static func mapError(_ error: Error) -> KakaoAuthError {
        if let sdkError = error as? SdkError, sdkError.isClientFailed {
            if case .ClientFailed(let reason, let message) = sdkError {
                if reason == .Cancelled {
                    return .cancelled
                }
                return .failed(message ?? LocaleStore.text("카카오 로그인에 실패했습니다."))
            }
        }
        return .failed(error.localizedDescription)
    }
}

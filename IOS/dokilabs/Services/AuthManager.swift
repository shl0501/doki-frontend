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
    /// 필수 약관 동의가 없는 계정은 앱 진입 전에 동의 화면을 거친다.
    /// 게스트는 계정이 없으므로 대상이 아니다.
    private(set) var needsTermsConsent = false
    var errorMessage: String?

    var canAccessApp: Bool {
        isAuthenticated || isGuest
    }

    func bootstrap() {
        // 게스트 플래그를 먼저 본다. 게스트도 세션 토큰을 저장하므로 토큰 유무로
        // 먼저 가르면 게스트가 로그인 회원으로 오인된다 — 닉네임 없는 "회원"이 되어
        // 앱을 켤 때마다 프로필 입력 화면이 떴다.
        if TokenStore.isGuest {
            isGuest = true
            isAuthenticated = false
            currentMember = nil
            // 토큰이 없는 경우(구버전)만 보충된다. 있으면 아무 일도 안 한다.
            Task { await ensureGuestSession() }
        } else if let token = TokenStore.accessToken, !token.isEmpty {
            currentMember = TokenStore.member
            isNewUser = TokenStore.isNewUser
            isAuthenticated = true
            isGuest = false
            // 게스트로 세어 둔 체험 분량을 지운다. 남겨 두면 계정을 만들고 들어와도
            // 같은 벽이 그대로 선다.
            GuestShortsGate.reset()
            GuestCallGate.reset()
            needsTermsConsent = requiresTermsConsent(for: currentMember)
        }
    }

    func continueAsGuest() {
        errorMessage = nil
        isGuest = true
        isAuthenticated = false
        currentMember = nil
        isNewUser = false
        needsTermsConsent = false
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

    private func requiresTermsConsent(for member: AuthMember?) -> Bool {
        guard let member else { return false }
        // 이 기기에 기록이 있으면 버전만 본다 — 약관이 개정되면(서버 버전 상승) 재동의.
        if let record = ConsentStore.record(memberId: member.id) {
            return record.version < ConsentStore.currentVersion
        }
        // 기록이 없어도 기존 회원이면 다시 묻지 않는다. 계정이 존재한다는 것 자체가
        // 가입 때 동의를 거쳤다는 뜻이다 — 동의 기록이 기기에만 남는 지금 구조에서
        // 재설치·기기 변경·재로그인마다 동의가 또 뜨던 원인. 서버 저장이 생기면
        // 이 규칙은 서버 기록 조회로 바뀐다.
        return isNewUser
    }

    /// 서버에서 약관 버전을 새로 받아 온 뒤 다시 판단한다.
    /// 약관이 개정되면(서버 버전 상승) 로그인돼 있던 사용자에게도 동의 화면이 뜬다.
    func refreshTermsConsentGate() {
        guard isAuthenticated else { return }
        needsTermsConsent = requiresTermsConsent(for: currentMember)
    }

    func completeTermsConsent(marketingOptIn: Bool) {
        guard let member = currentMember else { return }
        ConsentStore.saveAgreement(memberId: member.id, marketingOptIn: marketingOptIn)
        needsTermsConsent = false
    }

    /// 프로필 입력 화면은 **처음 가입한 계정**에만 뜬다.
    ///
    /// 닉네임 유무만 보면 기존 계정도 재로그인 때마다 붙잡힌다 — 기존 계정은
    /// [설정 > 계정 설정 > 프로필 수정]으로 언제든 채울 수 있으니 가입 때 한 번이면 된다.
    var needsProfileSetup: Bool {
        guard isAuthenticated, isNewUser, let member = currentMember else { return false }
        return (member.nickname ?? "").trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// 프로필 저장 성공. 게이트가 닫히도록 회원 정보를 갱신하고 신규 표시를 지운다.
    func applyProfile(nickname: String) {
        guard let member = currentMember else { return }
        let updated = AuthMember(id: member.id, email: member.email, nickname: nickname)
        currentMember = updated
        TokenStore.member = updated
        isNewUser = false
        TokenStore.isNewUser = false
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
            // 게스트로 세어 둔 체험 분량을 지운다. 남겨 두면 계정을 만들고 들어와도
            // 같은 벽이 그대로 선다.
            GuestShortsGate.reset()
            GuestCallGate.reset()
            needsTermsConsent = requiresTermsConsent(for: session.member)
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
            // 게스트로 세어 둔 체험 분량을 지운다. 남겨 두면 계정을 만들고 들어와도
            // 같은 벽이 그대로 선다.
            GuestShortsGate.reset()
            GuestCallGate.reset()
            needsTermsConsent = requiresTermsConsent(for: session.member)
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
            // 게스트로 세어 둔 체험 분량을 지운다. 남겨 두면 계정을 만들고 들어와도
            // 같은 벽이 그대로 선다.
            GuestShortsGate.reset()
            GuestCallGate.reset()
            needsTermsConsent = requiresTermsConsent(for: session.member)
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

    /// 회원 탈퇴. 서버 삭제가 성공해야만 로컬 세션을 정리한다 —
    /// 실패했는데 로그아웃만 되면 계정이 살아있는 채로 사라진 것처럼 보인다.
    func deleteAccount() async throws {
        let memberId = currentMember?.id
        isLoading = true
        defer { isLoading = false }

        try await MemberAPI.deleteAccount()
        if let memberId {
            ConsentStore.clear(memberId: memberId)
        }
        signOut()
    }

    func signOut() {
        GoogleAuthService.signOut()
        TokenStore.clear()
        currentMember = nil
        isNewUser = false
        isAuthenticated = false
        isGuest = false
        needsTermsConsent = false
        errorMessage = nil
    }
}

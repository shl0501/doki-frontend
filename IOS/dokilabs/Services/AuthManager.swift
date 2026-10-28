import Foundation
import Observation
import UIKit

@MainActor
@Observable
final class AuthManager {
    private(set) var isAuthenticated = false
    private(set) var isGuest = false
    private(set) var isLoading = false
    private(set) var isConsentLoading = false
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
            isConsentLoading = true
        }
    }

    func continueAsGuest() {
        errorMessage = nil
        isGuest = true
        isAuthenticated = false
        currentMember = nil
        isNewUser = false
        needsTermsConsent = false
        isConsentLoading = false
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
            return record.requiredTermsAgreed == false || record.version < ConsentStore.currentVersion
        }
        // 서버 조회 실패 때만 쓰는 오프라인 폴백이다. 로컬 기록이 없는 기존 회원을
        // 네트워크 장애만으로 막지는 않는다.
        return isNewUser
    }

    /// 서버에서 약관 버전을 새로 받아 온 뒤 다시 판단한다.
    /// 약관이 개정되면(서버 버전 상승) 로그인돼 있던 사용자에게도 동의 화면이 뜬다.
    func refreshTermsConsentGate() async {
        guard isAuthenticated, let member = currentMember else {
            isConsentLoading = false
            return
        }
        isConsentLoading = true
        defer { isConsentLoading = false }
        do {
            let response = try await ConsentAPI.fetch()
            ConsentStore.applyServerResponse(memberId: member.id, response)
            // 서버가 원본이다. 증빙 가능한 필수 동의 기록이 없거나 구버전이면
            // 기존 회원도 다시 동의를 받아 시각·버전·출처를 남긴다.
            let serverConsent = response.consent
            needsTermsConsent = serverConsent?.requiredTermsAgreedAt == nil
                || (serverConsent?.termsVersion ?? 0) < response.currentVersion
        } catch AuthAPIError.sessionRejected {
            // 토큰 갱신까지 거절됐다. 로컬 기록으로 동의 화면을 띄우면 저장이 영원히
            // 401 이라 갇힌다 — 로그인 화면으로 보낸다.
            expireSession()
        } catch {
            // 서버가 잠시 닿지 않으면 기존 로컬 기록과 is_new_user로 판단한다.
            needsTermsConsent = requiresTermsConsent(for: member)
        }
    }

    func completeTermsConsent(marketingOptIn: Bool) async -> Bool {
        guard let member = currentMember else { return false }
        do {
            let response = try await ConsentAPI.accept(
                termsVersion: ConsentStore.currentVersion,
                marketingOptIn: marketingOptIn
            )
            ConsentStore.applyServerResponse(memberId: member.id, response)
            needsTermsConsent = false
            return true
        } catch AuthAPIError.sessionRejected {
            expireSession()
            return false
        } catch {
            return false
        }
    }

    /// 서버가 저장된 세션을 받지 않는다. 로그아웃하고 로그인 화면에서 이유를 알린다.
    private func expireSession() {
        AuthLog.warning("member session rejected by server — signing out")
        signOut()
        errorMessage = AuthAPIError.sessionRejected.localizedDescription
    }

    /// 닉네임 또는 생년월일이 없으면 프로필 입력을 완료해야 한다.
    /// 소셜 제공자가 닉네임을 넘겨준 신규 계정과 생년월일이 없는 기존 계정도
    /// 연령 확인을 건너뛰지 않도록 `isNewUser`만으로 판단하지 않는다.
    var needsProfileSetup: Bool {
        guard isAuthenticated, let member = currentMember else { return false }
        return (member.nickname ?? "").trimmingCharacters(in: .whitespaces).isEmpty
            || (member.birthDate ?? "").isEmpty
    }

    /// 프로필 저장 성공. 게이트가 닫히도록 회원 정보를 갱신하고 신규 표시를 지운다.
    func applyProfile(nickname: String, birthDate: String?, gender: String?) {
        guard let member = currentMember else { return }
        let updated = AuthMember(
            id: member.id,
            email: member.email,
            nickname: nickname,
            birthDate: birthDate,
            gender: gender
        )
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
            guard await GuestSession.saveMemberSession(session) else {
                throw AuthAPIError.server(message: LocaleStore.text("로그인 정보를 저장하지 못했습니다. 앱을 다시 설치하거나 서명 설정을 확인해 주세요."))
            }
            currentMember = session.member
            isNewUser = session.isNewUser
            isAuthenticated = true
            isGuest = false
            // 게스트로 세어 둔 체험 분량을 지운다. 남겨 두면 계정을 만들고 들어와도
            // 같은 벽이 그대로 선다.
            GuestShortsGate.reset()
            GuestCallGate.reset()
            // 신규 가입이면 동의 전 상태를 기기에 남긴다. isNewUser 는 프로필 저장 뒤 지워지므로
            // 동의 조회가 실패했을 때의 폴백 근거로 이것을 쓴다.
            if session.isNewUser { ConsentStore.markPending(memberId: session.member.id) }
            needsTermsConsent = requiresTermsConsent(for: session.member)
            await refreshTermsConsentGate()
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
            errorMessage = LocaleStore.text("로그인에 실패했습니다. 잠시 후 다시 시도해 주세요.")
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
            guard await GuestSession.saveMemberSession(session) else {
                throw AuthAPIError.server(message: LocaleStore.text("로그인 정보를 저장하지 못했습니다. 앱을 다시 설치하거나 서명 설정을 확인해 주세요."))
            }
            currentMember = session.member
            isNewUser = session.isNewUser
            isAuthenticated = true
            isGuest = false
            // 게스트로 세어 둔 체험 분량을 지운다. 남겨 두면 계정을 만들고 들어와도
            // 같은 벽이 그대로 선다.
            GuestShortsGate.reset()
            GuestCallGate.reset()
            // 신규 가입이면 동의 전 상태를 기기에 남긴다. isNewUser 는 프로필 저장 뒤 지워지므로
            // 동의 조회가 실패했을 때의 폴백 근거로 이것을 쓴다.
            if session.isNewUser { ConsentStore.markPending(memberId: session.member.id) }
            needsTermsConsent = requiresTermsConsent(for: session.member)
            await refreshTermsConsentGate()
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
            guard await GuestSession.saveMemberSession(session) else {
                throw AuthAPIError.server(message: LocaleStore.text("로그인 정보를 저장하지 못했습니다. 앱을 다시 설치하거나 서명 설정을 확인해 주세요."))
            }
            currentMember = session.member
            isNewUser = session.isNewUser
            isAuthenticated = true
            isGuest = false
            // 게스트로 세어 둔 체험 분량을 지운다. 남겨 두면 계정을 만들고 들어와도
            // 같은 벽이 그대로 선다.
            GuestShortsGate.reset()
            GuestCallGate.reset()
            // 신규 가입이면 동의 전 상태를 기기에 남긴다. isNewUser 는 프로필 저장 뒤 지워지므로
            // 동의 조회가 실패했을 때의 폴백 근거로 이것을 쓴다.
            if session.isNewUser { ConsentStore.markPending(memberId: session.member.id) }
            needsTermsConsent = requiresTermsConsent(for: session.member)
            await refreshTermsConsentGate()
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
            errorMessage = LocaleStore.text("로그인에 실패했습니다. 잠시 후 다시 시도해 주세요.")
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
        PushTokenAPI.unregister()
        NotificationPermissionAPI.unregister()
        MorningCallStore.shared.reset()
        MorningCallInbox.shared.reset()
        // 로그아웃한 기기에서 이전 계정의 모닝콜 알람이 울리지 않게 한다.
        MorningCallAlarms.cancelAll()
        GoogleAuthService.signOut()
        TokenStore.clear()
        currentMember = nil
        isNewUser = false
        isAuthenticated = false
        isGuest = false
        needsTermsConsent = false
        isConsentLoading = false
        errorMessage = nil
    }
}

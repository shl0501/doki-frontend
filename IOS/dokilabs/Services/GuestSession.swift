import Foundation

/// 게스트 세션 발급을 한 곳으로 모은다.
///
/// 대화 목록·이력 API 는 인증이 필수라(`get_required_member_id`) 게스트도 토큰이 있어야 한다.
/// 화면 여러 곳이 동시에 요청하면 발급이 중복되므로 진행 중인 작업을 공유한다.
actor GuestSession {
    private static let shared = GuestSession()

    private var issuing: Task<Void, Never>?

    /// 토큰이 없으면 발급받아 저장한다. 이미 있으면 아무것도 하지 않는다.
    static func ensure() async {
        await shared.run(force: false)
    }

    /// 401 을 받은 뒤처럼 기존 토큰이 무효일 때 강제로 다시 받는다.
    static func refresh() async {
        await shared.run(force: true)
    }

    private func run(force: Bool) async {
        if !force, let token = TokenStore.accessToken, !token.isEmpty { return }

        // 이미 발급 중이면 그 작업을 기다린다(중복 발급 방지).
        if let issuing {
            await issuing.value
            return
        }

        let task = Task<Void, Never> {
            do {
                let session = try await AuthAPI.signInAsGuest()
                TokenStore.save(session: session, asGuest: true)
                AuthLog.info("Guest session issued | memberId=\(session.member.id)")
                // 이제 토큰을 붙일 주인이 생겼다. 푸시 토큰이 로그인보다 먼저
                // 도착했다면 그때는 못 올렸으므로 여기서 다시 올린다.
                await PushTokenAPI.resend()
            } catch {
                AuthLog.error("Guest session failed | \(error.localizedDescription)")
            }
        }
        issuing = task
        await task.value
        issuing = nil
    }
}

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
            // 401 로 들어온 갱신 요청은 먼저 리프레시 토큰으로 세션을 살린다.
            //
            // **예전에는 여기서 무조건 새 게스트를 받아 저장했다.** 로그인한 회원의
            // 액세스 토큰이 만료(7일)돼 401 이 나면, 회원 세션이 통째로 게스트로
            // 바뀌었다 — 로그인이 며칠마다 풀리고 관계 단계·동의까지 초기화되던 원인.
            if force, await Self.rotateSession() { return }

            // 회원 세션은 게스트 발급으로 대체하지 않는다. 리프레시까지 실패했으면
            // 세션이 정말 끝난 것이므로 지워서 다음 실행에서 로그인 화면으로 보낸다.
            if force, !TokenStore.isGuest, TokenStore.member != nil {
                AuthLog.warning("member session expired beyond refresh — clearing for re-login")
                TokenStore.clear()
                return
            }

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

    /// 리프레시 토큰으로 세션을 회전시킨다. 성공하면 true — 회원이든 게스트든 그대로 이어진다.
    private static func rotateSession() async -> Bool {
        guard let refresh = TokenStore.refreshToken, !refresh.isEmpty else { return false }
        do {
            let session = try await AuthAPI.refreshSession(refreshToken: refresh)
            TokenStore.save(session: session, asGuest: TokenStore.isGuest)
            AuthLog.info("session rotated | memberId=\(session.member.id)")
            return true
        } catch {
            AuthLog.error("session rotation failed | \(error.localizedDescription)")
            return false
        }
    }
}

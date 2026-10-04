import Foundation

/// 게스트 세션 발급을 한 곳으로 모은다.
///
/// 대화 목록·이력 API 는 인증이 필수라(`get_required_member_id`) 게스트도 토큰이 있어야 한다.
/// 화면 여러 곳이 동시에 요청하면 발급이 중복되므로 진행 중인 작업을 공유한다.
@MainActor
final class GuestSession {
    private static let shared = GuestSession()

    private var issuing: Task<Void, Never>?
    private var issueGeneration = 0

    /// 토큰이 없으면 발급받아 저장한다. 이미 있으면 아무것도 하지 않는다.
    static func ensure() async {
        await shared.run(force: false, replacing: nil)
    }

    /// 401 을 받은 요청이 실제로 사용한 토큰이 아직 현재 토큰일 때만 갱신한다.
    /// 로그인과 겹친 오래된 요청의 401 이 새 회원 세션을 지우는 경쟁 조건을 막는다.
    static func refresh(ifCurrentTokenIs observedToken: String?) async {
        await shared.run(force: true, replacing: observedToken)
    }

    /// 회원 로그인을 게스트 발급과 같은 MainActor 직렬 구간에서 처리한다.
    /// 로그인 전에 시작된 게스트 요청이 아직 네트워크를 기다리는 중이라면 취소하고,
    /// 그 뒤 회원 세션을 저장해 늦은 게스트 응답이 회원 토큰 뒤에 올 수 없게 한다.
    static func saveMemberSession(_ session: GoogleAuthResponse) async -> Bool {
        await shared.saveMemberSession(session)
    }

    private func saveMemberSession(_ session: GoogleAuthResponse) -> Bool {
        issueGeneration &+= 1
        issuing?.cancel()
        issuing = nil
        return TokenStore.save(session: session)
    }

    private func run(force: Bool, replacing observedToken: String?) async {
        if !force, let token = TokenStore.accessToken, !token.isEmpty { return }
        // 로그인 회원의 토큰이 사라졌다고 새 게스트를 발급하면 화면과 계정이
        // 조용히 바뀐다. 게스트 발급은 명시적으로 게스트로 들어온 경우에만 한다.
        if !force, !TokenStore.isGuest { return }
        if force, TokenStore.accessToken != observedToken {
            AuthLog.info("session refresh skipped — request used an older token")
            return
        }

        // 이미 발급 중이면 그 작업을 기다린다(중복 발급 방지).
        if let issuing {
            await issuing.value
            return
        }

        issueGeneration &+= 1
        let generation = issueGeneration
        let task = Task<Void, Never> {
            // actor 대기 중 로그인이 끝났을 수도 있다. 401 을 본 토큰과 지금 토큰이
            // 달라졌으면 새 토큰을 건드리지 않고 호출부의 재시도에 맡긴다.
            if force, TokenStore.accessToken != observedToken {
                AuthLog.info("session refresh skipped after wait — token already changed")
                return
            }

            // 401 로 들어온 갱신 요청은 먼저 리프레시 토큰으로 세션을 살린다.
            //
            // **예전에는 여기서 무조건 새 게스트를 받아 저장했다.** 로그인한 회원의
            // 액세스 토큰이 만료(7일)돼 401 이 나면, 회원 세션이 통째로 게스트로
            // 바뀌었다 — 로그인이 며칠마다 풀리고 관계 단계·동의까지 초기화되던 원인.
            if force {
                do {
                    if try await Self.rotateSession(replacing: observedToken) { return }
                } catch AuthAPIError.sessionRejected {
                    if TokenStore.accessToken != observedToken { return }
                    if !TokenStore.isGuest, TokenStore.member != nil {
                        Self.expireMemberSession()
                        return
                    }
                } catch {
                    // 네트워크 오류나 서버 장애는 세션 만료의 증거가 아니다.
                    // 회원 토큰을 지우지 않고 다음 요청에서 다시 갱신한다.
                    AuthLog.error("session rotation unavailable | \(error.localizedDescription)")
                    if !TokenStore.isGuest { return }
                }
            }

            if TokenStore.accessToken != observedToken { return }

            // 회원 세션은 게스트 발급으로 대체하지 않는다. 리프레시까지 실패했으면
            // 세션이 정말 끝난 것이므로 지워서 다음 실행에서 로그인 화면으로 보낸다.
            if force, !TokenStore.isGuest, TokenStore.member != nil {
                Self.expireMemberSession()
                return
            }

            if !TokenStore.isGuest { return }

            do {
                let session = try await AuthAPI.signInAsGuest()
                guard !Task.isCancelled else {
                    AuthLog.info("cancelled guest response discarded after member sign-in")
                    return
                }
                guard TokenStore.save(session: session, asGuest: true) else {
                    AuthLog.info("stale guest response discarded")
                    return
                }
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
        // 로그인 취소 뒤 새 작업이 생겼다면, 이전 작업의 종료가 새 작업 포인터를
        // 지워 버리면 안 된다.
        if issueGeneration == generation {
            issuing = nil
        }
    }

    /// 리프레시 토큰으로 세션을 회전시킨다. 성공하면 true — 회원이든 게스트든 그대로 이어진다.
    private static func rotateSession(replacing observedToken: String?) async throws -> Bool {
        guard let refresh = TokenStore.refreshToken, !refresh.isEmpty else { return false }
        let session = try await AuthAPI.refreshSession(refreshToken: refresh)
        // 네트워크를 기다리는 동안 다른 로그인에 성공했으면 오래된 갱신 응답을 버린다.
        if TokenStore.accessToken != observedToken {
            AuthLog.info("stale session rotation discarded after sign-in")
            return true
        }
        TokenStore.save(session: session, asGuest: TokenStore.isGuest)
        AuthLog.info("session rotated | memberId=\(session.member.id)")
        return true
    }

    private static func expireMemberSession() {
        AuthLog.warning("member session expired — requesting re-login")
        TokenStore.clear()
        NotificationCenter.default.post(name: .memberSessionExpired, object: nil)
    }
}

extension Notification.Name {
    static let memberSessionExpired = Notification.Name("dokilabs.memberSessionExpired")
}

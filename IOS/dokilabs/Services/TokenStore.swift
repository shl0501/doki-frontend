import Foundation

enum TokenStore {
    private(set) static var sessionGeneration = 0
    private static let accessTokenAccount = "accessToken"
    private static let refreshTokenAccount = "refreshToken"
    private static let memberAccount = "member"
    private static let isNewUserKey = "dokilabs.isNewUser"
    private static let isGuestKey = "dokilabs.isGuest"

    static var isGuest: Bool {
        get { UserDefaults.standard.bool(forKey: isGuestKey) }
        set {
            if isGuest != newValue { sessionGeneration &+= 1 }
            UserDefaults.standard.set(newValue, forKey: isGuestKey)
        }
    }

    static var accessToken: String? {
        get { KeychainStore.load(account: accessTokenAccount) }
        set {
            if accessToken != newValue { sessionGeneration &+= 1 }
            if let newValue {
                KeychainStore.save(newValue, account: accessTokenAccount)
            } else {
                KeychainStore.delete(account: accessTokenAccount)
            }
        }
    }

    /// 액세스 토큰(7일)이 만료됐을 때 세션을 살릴 열쇠. 없으면 재로그인뿐이다.
    static var refreshToken: String? {
        get { KeychainStore.load(account: refreshTokenAccount) }
        set {
            if let newValue {
                KeychainStore.save(newValue, account: refreshTokenAccount)
            } else {
                KeychainStore.delete(account: refreshTokenAccount)
            }
        }
    }

    static var isNewUser: Bool {
        get { UserDefaults.standard.bool(forKey: isNewUserKey) }
        set { UserDefaults.standard.set(newValue, forKey: isNewUserKey) }
    }

    static var member: AuthMember? {
        get {
            guard let json = KeychainStore.load(account: memberAccount) else { return nil }
            guard let data = json.data(using: .utf8) else { return nil }
            return try? JSONDecoder().decode(AuthMember.self, from: data)
        }
        set {
            if let newValue,
               let data = try? JSONEncoder().encode(newValue),
               let json = String(data: data, encoding: .utf8) {
                KeychainStore.save(json, account: memberAccount)
            } else {
                KeychainStore.delete(account: memberAccount)
            }
        }
    }

    /// 게스트 세션도 토큰을 저장한다(목록·이력 API 가 인증 필수라). 다만 게스트 상태는
    /// 유지해야 하므로 asGuest 면 isGuest 를 끄지 않는다 — 끄면 로그인 사용자로 오인된다.
    @discardableResult
    static func save(session: GoogleAuthResponse, asGuest: Bool = false) -> Bool {
        // 게스트 발급 요청이 날아간 뒤 사용자가 로그인할 수 있다. 그 늦은 응답이
        // 방금 받은 회원 토큰 위에 도착해도 회원 세션을 게스트로 덮으면 안 된다.
        // `continueAsGuest()` 는 먼저 isGuest=true 로 바꾸므로 정상 게스트 진입은 통과한다.
        if asGuest, !isGuest, member != nil {
            AuthLog.warning("discarding stale guest session after member sign-in")
            return false
        }

        // 주인이 바뀌면 관계 캐시를 비운다. 안 그러면 새 계정(앱 재설치로 새로 발급된
        // 게스트 포함)이 이전 사람의 단계를 그대로 물려받아 여자친구로 보인다.
        let switched = member?.id != session.member.id
        isGuest = asGuest
        accessToken = session.accessToken
        // 리프레시 토큰은 회전식이라 응답에 있을 때만 갈아 끼운다.
        if let refresh = session.refreshToken, !refresh.isEmpty {
            refreshToken = refresh
        }
        member = session.member
        isNewUser = session.isNewUser
        guard accessToken == session.accessToken, member?.id == session.member.id else {
            AuthLog.error("session could not be persisted in Keychain")
            clear()
            return false
        }
        if switched {
            Task { @MainActor in RelationshipStage.clear() }
        }
        return true
    }

    static func clear() {
        accessToken = nil
        refreshToken = nil
        member = nil
        isNewUser = false
        isGuest = false
        Task { @MainActor in RelationshipStage.clear() }
    }
}

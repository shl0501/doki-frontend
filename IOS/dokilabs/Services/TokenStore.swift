import Foundation

enum TokenStore {
    private static let accessTokenAccount = "accessToken"
    private static let memberAccount = "member"
    private static let isNewUserKey = "dokilabs.isNewUser"
    private static let isGuestKey = "dokilabs.isGuest"

    static var isGuest: Bool {
        get { UserDefaults.standard.bool(forKey: isGuestKey) }
        set { UserDefaults.standard.set(newValue, forKey: isGuestKey) }
    }

    static var accessToken: String? {
        get { KeychainStore.load(account: accessTokenAccount) }
        set {
            if let newValue {
                KeychainStore.save(newValue, account: accessTokenAccount)
            } else {
                KeychainStore.delete(account: accessTokenAccount)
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
    static func save(session: GoogleAuthResponse, asGuest: Bool = false) {
        // 주인이 바뀌면 관계 캐시를 비운다. 안 그러면 새 계정(앱 재설치로 새로 발급된
        // 게스트 포함)이 이전 사람의 단계를 그대로 물려받아 여자친구로 보인다.
        let switched = member?.id != session.member.id
        isGuest = asGuest
        accessToken = session.accessToken
        member = session.member
        isNewUser = session.isNewUser
        if switched {
            Task { @MainActor in RelationshipStage.clear() }
        }
    }

    static func clear() {
        accessToken = nil
        member = nil
        isNewUser = false
        isGuest = false
        Task { @MainActor in RelationshipStage.clear() }
    }
}

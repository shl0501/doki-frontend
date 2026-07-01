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

    static func save(session: GoogleAuthResponse) {
        isGuest = false
        accessToken = session.accessToken
        member = session.member
        isNewUser = session.isNewUser
    }

    static func clear() {
        accessToken = nil
        member = nil
        isNewUser = false
        isGuest = false
    }
}

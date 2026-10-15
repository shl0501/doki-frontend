import Foundation
import Security

enum KeychainStore {
    private static let service = Bundle.main.bundleIdentifier ?? "com.dokilabs.dokilabs"

#if DEBUG
    // Unsigned simulator test hosts cannot access Keychain. Tests opt in
    // explicitly; normal Debug app runs attempt the system Keychain first.
    private static let testLock = NSLock()
    nonisolated(unsafe) private static var testValues: [String: String]?

    static func useInMemoryForTests(_ enabled: Bool) {
        testLock.withLock { testValues = enabled ? [:] : nil }
    }
#endif

#if DEBUG && targetEnvironment(simulator)
    // Ad-hoc simulator signatures can omit the Keychain entitlement. Keep a
    // process-local session for interactive QA; nothing is written to disk.
    private static let simulatorLock = NSLock()
    nonisolated(unsafe) private static var simulatorValues: [String: String] = [:]
#endif

    static func save(_ value: String, account: String) {
#if DEBUG
        if testLock.withLock({ () -> Bool in
            guard testValues != nil else { return false }
            testValues?[account] = value
            return true
        }) { return }
#endif
        let data = Data(value.utf8)

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]

        SecItemDelete(query as CFDictionary)

        var attributes = query
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly

        let status = SecItemAdd(attributes as CFDictionary, nil)
        if status != errSecSuccess {
#if DEBUG && targetEnvironment(simulator)
            if status == errSecMissingEntitlement {
                simulatorLock.withLock { simulatorValues[account] = value }
                AuthLog.warning("Keychain unavailable in simulator; session kept in memory | account=\(account)")
                return
            }
#endif
            AuthLog.error("Keychain save failed | account=\(account) status=\(status)")
        }
    }

    static func load(account: String) -> String? {
#if DEBUG
        if let value = testLock.withLock({ testValues.map { $0[account] } }) {
            return value
        }
#endif
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
#if DEBUG && targetEnvironment(simulator)
        if status == errSecMissingEntitlement {
            return simulatorLock.withLock { simulatorValues[account] }
        }
#endif
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete(account: String) {
#if DEBUG
        if testLock.withLock({ () -> Bool in
            guard testValues != nil else { return false }
            testValues?.removeValue(forKey: account)
            return true
        }) { return }
#endif
#if DEBUG && targetEnvironment(simulator)
        simulatorLock.withLock { _ = simulatorValues.removeValue(forKey: account) }
#endif
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}

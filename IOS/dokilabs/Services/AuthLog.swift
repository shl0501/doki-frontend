import Foundation
import os

enum AuthLog {
    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.dokilabs.dokilabs", category: "Auth")

    static func info(_ message: String) {
        logger.info("\(message, privacy: .public)")
        #if DEBUG
        print("[Auth][INFO] \(message)")
        #endif
    }

    static func warning(_ message: String) {
        logger.warning("\(message, privacy: .public)")
        #if DEBUG
        print("[Auth][WARN] \(message)")
        #endif
    }

    static func error(_ message: String) {
        logger.error("\(message, privacy: .public)")
        #if DEBUG
        print("[Auth][ERROR] \(message)")
        #endif
    }

    static func tokenFingerprint(_ token: String) -> String {
        guard !token.isEmpty else { return "empty" }
        let prefix = token.prefix(16)
        let suffix = token.suffix(12)
        return "len=\(token.count) prefix=\(prefix)...suffix=...\(suffix)"
    }
}

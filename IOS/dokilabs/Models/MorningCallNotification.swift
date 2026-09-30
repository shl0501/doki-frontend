import Foundation

struct MorningCallNotification: Identifiable, Equatable {
    let id: Int
    let characterID: Int
    let expiresAt: Date

    init?(userInfo: [AnyHashable: Any], now: Date = Date()) {
        guard userInfo["type"] as? String == "morning_call",
              let rawID = userInfo["occurrence_id"] as? String, let id = Int(rawID), id > 0,
              let rawCharacter = userInfo["character_id"] as? String, let characterID = Int(rawCharacter), characterID > 0,
              let expiry = userInfo["expires_at"] as? String else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let fractional = formatter.date(from: expiry)
        formatter.formatOptions = [.withInternetDateTime]
        guard let expiresAt = fractional ?? formatter.date(from: expiry), expiresAt > now else { return nil }
        self.id = id
        self.characterID = characterID
        self.expiresAt = expiresAt
    }
}

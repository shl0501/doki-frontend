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

/// 받지 못하고 만료된 회차(`morning_call_missed`). 서버가 울렸던 기기에만 한 번 보낸다.
/// 알림 문구는 서버가 aps.alert 로 싣고, 앱은 울리던 알람·수신 화면을 정리하는 데만 쓴다.
struct MorningCallMissed: Equatable {
    let id: Int
    let characterID: Int

    init?(userInfo: [AnyHashable: Any]) {
        guard userInfo["type"] as? String == "morning_call_missed",
              let rawID = userInfo["occurrence_id"] as? String, let id = Int(rawID), id > 0,
              let rawCharacter = userInfo["character_id"] as? String, let characterID = Int(rawCharacter), characterID > 0
        else { return nil }
        self.id = id
        self.characterID = characterID
    }
}

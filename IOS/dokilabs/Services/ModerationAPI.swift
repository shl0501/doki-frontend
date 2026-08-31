import Foundation

/// 신고·차단. App Store 1.2 대응 — 부적절 콘텐츠 신고와 캐릭터 차단.
enum ModerationAPI {
    enum ReportTarget: String {
        case message, shorts, gallery, character
    }

    struct ReportReason: Identifiable, Decodable {
        let id: String
        let title: String

        /// 신고 사유 목록. 서버 설정(moderation.report_reasons, JSON)이 원본이고
        /// 못 받았으면 내장 목록으로 떨어진다.
        static var all: [ReportReason] {
            if let data = RemoteConfig.string("moderation.report_reasons").data(using: .utf8),
               let decoded = try? JSONDecoder().decode([ReportReason].self, from: data),
               !decoded.isEmpty {
                return decoded
            }
            return builtin
        }

        private static let builtin: [ReportReason] = [
            ReportReason(id: "sexual", title: "음란성 또는 선정적인 내용"),
            ReportReason(id: "violence", title: "폭력적이거나 혐오스러운 내용"),
            ReportReason(id: "illegal", title: "불법 정보 또는 위험한 내용"),
            ReportReason(id: "privacy", title: "개인정보 또는 권리 침해"),
            ReportReason(id: "other", title: "기타"),
        ]
    }

    struct BlockedCharacter: Decodable, Identifiable {
        let characterID: Int
        let name: String?
        var id: Int { characterID }

        enum CodingKeys: String, CodingKey {
            case characterID = "character_id"
            case name
        }
    }

    static func report(
        target: ReportTarget,
        targetID: Int,
        reason: String,
        detail: String?,
        snapshot: String? = nil
    ) async -> Bool {
        var body: [String: Any] = [
            "target_type": target.rawValue,
            "target_id": targetID,
            "reason": reason,
        ]
        if let detail, !detail.isEmpty { body["detail"] = detail }
        if let snapshot, !snapshot.isEmpty { body["snapshot"] = snapshot }
        return await send(path: "/api/v1/reports", method: "POST", body: body)
    }

    static func block(characterID: Int) async -> Bool {
        await send(path: "/api/v1/characters/\(characterID)/block", method: "POST", body: nil)
    }

    static func unblock(characterID: Int) async -> Bool {
        await send(path: "/api/v1/characters/\(characterID)/block", method: "DELETE", body: nil)
    }

    static func blockedCharacters() async -> [BlockedCharacter] {
        struct Response: Decodable { let blocks: [BlockedCharacter] }
        let url = AppConfig.apiBaseURL.appending(path: "/api/v1/members/me/blocks")
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        if let token = TokenStore.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let decoded = try? JSONDecoder().decode(Response.self, from: data)
        else { return [] }
        return decoded.blocks
    }

    private static func send(path: String, method: String, body: [String: Any]?) async -> Bool {
        let url = AppConfig.apiBaseURL.appending(path: path)
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 10
        if let token = TokenStore.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        }
        guard let (_, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse else { return false }
        return (200..<300).contains(http.statusCode)
    }
}

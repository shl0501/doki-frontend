import Foundation

/// 말하기 뒤에 이어 붙일 행동 클립을 서버에서 고른다.
///
/// 한 턴 응답에 끼워 넣지 않고 따로 부르는 이유는 지연 때문이다. 이 클립은 캐릭터가
/// 말을 마친 **뒤에야** 화면에 쓰이므로 답변을 붙잡아 둘 이유가 없다. 답변을 받자마자
/// 부르면 음성이 흐르는 6~10초 안에 고르기(가벼운 모델, 2.5초 상한)와 내려받기(8MB 남짓)가
/// 모두 끝난다.
enum FollowupClipAPI {
    struct Clip: Decodable {
        let clipKey: String
        let url: String
        let title: String?

        enum CodingKeys: String, CodingKey {
            case clipKey = "clip_key"
            case url, title
        }
    }

    struct Pick: Decodable {
        let clip: Clip?
        /// emotion = 말 끝난 뒤 감정 클립 · speaking = 기본 연출(말하는 동안 튼다)
        let kind: String
        /// 고른 클립의 무드. 끝난 뒤 idle 을 이 무드로 잇는다.
        let mood: String?
    }

    /// `userMessage` 는 그 턴에 사용자가 한 말이다. 캐릭터 대사만 보면 같은 "괜찮아요" 가
    /// 웃음인지 서운함인지 안 갈린다 — 서버가 이 두 줄로 맥락을 만든다.
    static func pick(
        characterID: Int, replyText: String, userMessage: String, stage: Int?
    ) async -> Pick? {
        guard !replyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        var req = URLRequest(
            url: AppConfig.apiBaseURL.appending(path: "/api/v1/characters/\(characterID)/followup-clip")
        )
        req.httpMethod = "POST"
        req.timeoutInterval = 8
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token = TokenStore.accessToken {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        var body: [String: Any] = ["reply_text": replyText]
        let trimmed = userMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { body["user_message"] = trimmed }
        if let stage { body["stage"] = stage }
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        guard let (data, _) = try? await URLSession.shared.data(for: req) else { return nil }
        return try? JSONDecoder().decode(Pick.self, from: data)
    }
}

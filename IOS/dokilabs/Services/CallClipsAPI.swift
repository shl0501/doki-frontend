import Foundation

/// 통화 화면이 재생하는 클립 1개. 백엔드 `CallClip`(GET /call-clips)과 1:1.
struct CallClip: Decodable, Equatable {
    let clipKey: String
    let url: String
    let reverseURL: String?
    let title: String?
    let description: String?
    let mood: String?
    let triggers: [String]
    let moodFrom: String?

    enum CodingKeys: String, CodingKey {
        case url, title, description, mood, triggers
        case clipKey = "clip_key"
        case reverseURL = "reverse_url"
        case moodFrom = "mood_from"
    }

    var videoURL: URL? { URL(string: url) }
}

/// 재생 역할별로 묶인 클립 묶음. idle 만 무드별 dict 다(ADR-0014 ClipMood: good/bad).
struct CallClips: Decodable, Equatable {
    let characterId: Int
    let idle: [String: [CallClip]]
    let speaking: [CallClip]
    let reaction: [CallClip]
    let followup: [CallClip]

    enum CodingKeys: String, CodingKey {
        case idle, speaking, reaction, followup
        case characterId = "character_id"
    }

    /// 해당 무드의 대기 영상 URL. 무드 풀이 비면 다른 무드로 폴백한다(빈 화면 방지).
    func idleURLs(mood: String) -> [URL] {
        let pool = idle[mood] ?? []
        let resolved = pool.isEmpty ? idle.values.flatMap { $0 } : pool
        return resolved.compactMap(\.videoURL)
    }
}

enum CallClipsAPI {
    static func fetch(characterID: Int) async throws -> CallClips {
        let url = AppConfig.apiBaseURL.appending(path: "/api/v1/characters/\(characterID)/call-clips")
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 15

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(CallClips.self, from: data)
    }
}

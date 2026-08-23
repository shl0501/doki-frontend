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
    /// 입이 움직이는 세그먼트 세트. idle 계열에만 있다.
    let lipsyncManifestURL: String?

    enum CodingKeys: String, CodingKey {
        case url, title, description, mood, triggers
        case clipKey = "clip_key"
        case reverseURL = "reverse_url"
        case moodFrom = "mood_from"
        case lipsyncManifestURL = "lipsync_manifest_url"
    }

    var videoURL: URL? { URL(string: url) }
}

/// 재생 역할별로 묶인 클립 묶음. idle 만 무드별 dict 다(ADR-0014 ClipMood: good/bad).
struct CallClips: Decodable, Equatable {
    let characterId: Int
    /// 서버가 실제로 고른 단계. 요청한 단계의 세트가 아직 없으면 아래 단계로 내려온다(ADR-0015).
    /// 요청값과 다르면 '그 단계 세트는 없다'는 뜻이다.
    let stage: Int
    let idle: [String: [CallClip]]
    let speaking: [CallClip]
    let reaction: [CallClip]
    let followup: [CallClip]

    enum CodingKeys: String, CodingKey {
        case stage, idle, speaking, reaction, followup
        case characterId = "character_id"
    }

    /// 해당 무드의 대기 영상 URL. 무드 풀이 비면 다른 무드로 폴백한다(빈 화면 방지).
    /// 이 무드의 립싱크 세트. 있으면 통짜 idle 대신 세그먼트로 튼다.
    ///
    /// 첫 번째 것만 쓴다 — 세그먼트 재생은 링 하나를 계속 도는 구조라 여러 벌을
    /// 번갈아 틀 자리가 없다. 무드가 바뀌면 그때 다시 고른다.
    /// 이 기분에 쓸 idle 립싱크 세트 **전부**. 하나만 쓰면 같은 12초가 계속 돈다.
    func lipsyncManifests(mood: String) -> [URL] {
        let pool = idle[mood] ?? []
        let resolved = pool.isEmpty ? idle.values.flatMap { $0 } : pool
        return resolved.compactMap(\.lipsyncManifestURL).compactMap(URL.init(string:))
    }

    /// 말하기 클립. 감정이 안 잡히는 턴의 기본 연출이라 언제 필요할지 몰라
    /// idle 처럼 통화 시작 때 미리 받아 둔다.
    var speakingURLs: [URL] {
        speaking.compactMap(\.videoURL)
    }

    func idleURLs(mood: String) -> [URL] {
        let pool = idle[mood] ?? []
        let resolved = pool.isEmpty ? idle.values.flatMap { $0 } : pool
        return resolved.compactMap(\.videoURL)
    }
}

enum CallClipsAPI {
    /// `stage`를 주면 그 단계의 세트를 요청한다. 주지 않으면 서버 기본값(1단계)이다.
    static func fetch(characterID: Int, stage: Int? = nil) async throws -> CallClips {
        var url = AppConfig.apiBaseURL.appending(path: "/api/v1/characters/\(characterID)/call-clips")
        if let stage {
            url.append(queryItems: [URLQueryItem(name: "stage", value: String(stage))])
        }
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

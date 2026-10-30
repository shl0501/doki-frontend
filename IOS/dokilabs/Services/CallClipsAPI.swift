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
    /// 말하기 클립. 감정이 안 잡히는 턴의 기본 연출이라 언제 필요할지 몰라
    /// idle 처럼 통화 시작 때 미리 받아 둔다.
    var speakingURLs: [URL] {
        speaking.compactMap(\.videoURL)
    }

    /// 기다리는 동안 트는 "곰곰히 생각하는" 클립.
    ///
    /// 사용자가 채팅을 보내면 답과 행동이 정해질 때까지 3초 남짓 빈다. 그 사이
    /// 대기 영상만 돌면 말을 걸었는데 아무 반응이 없는 것처럼 보인다.
    ///
    /// 세트에 따라 이름이 `thinking` 이거나 `thinking_good` 이다(신·구 체계).
    /// 지금은 진입상태가 하나뿐이라 한 개만 쓴다 — `thinking_bad` 가 생기면
    /// 여기서 둘을 번갈아 내주면 된다.
    var thinkingURLs: [URL] {
        (reaction + followup)
            .filter { $0.clipKey.hasPrefix("thinking") }
            .compactMap(\.videoURL)
    }

    func idleURLs(mood: String) -> [URL] {
        let pool = idle[mood] ?? []
        let resolved = pool.isEmpty ? idle.values.flatMap { $0 } : pool
        return resolved.compactMap(\.videoURL)
    }

    /// 인사에 쓰일 만한 클립. 통화가 붙고 **처음 트는 게 이것**이라 제일 먼저 받아야 한다.
    ///
    /// 어느 클립이 뽑힐지는 서버가 첫 턴에 정하므로 미리 알 수 없다. 대신 인사 자리에
    /// 올 만한 것들(손 흔들기·인사·고개 숙이기)을 앞에 세워 둔다 — 맞으면 기다림이 없고,
    /// 빗나가도 어차피 이번 단계에서 쓸 클립이라 버려지지 않는다.
    var greetingURLs: [URL] {
        reaction
            .filter { clip in
                ["greet", "wave", "bow"].contains { clip.clipKey.contains($0) }
            }
            .compactMap(\.videoURL)
    }

    /// 통화가 붙은 뒤 뒤에서 순서대로 받아 둘 이번 단계 클립 전부.
    ///
    /// 순서가 곧 우선순위다. 인사 → reaction(턴마다 고르는 축이라 가장 자주 쓰인다)
    /// → followup → 지금 무드가 아닌 idle. 앞엣것이 늦게 오면 그만큼 화면이 기다린다.
    ///
    /// 이미 받아 둔 것은 `CallMediaCache` 가 알아서 건너뛰므로 여기서 거르지 않는다.
    func backgroundURLs(mood: String) -> [URL] {
        let greetings = greetingURLs
        let seen = Set(greetings)

        let rest = (reaction + followup).compactMap(\.videoURL).filter { !seen.contains($0) }
        let otherMoodIdle = idle
            .filter { $0.key != mood }
            .values.flatMap { $0 }
            .compactMap(\.videoURL)

        return greetings + rest + otherMoodIdle
    }
}

enum CallClipsAPI {
    /// `stage`를 주면 그 단계의 세트를 요청한다. 주지 않으면 서버 기본값(1단계)이다.
    /// 서버는 요청 단계를 회원이 연 단계까지 내리므로 토큰을 붙인다(없으면 1단계).
    static func fetch(characterID: Int, stage: Int? = nil, transport: URLSession = .shared) async throws -> CallClips {
        var url = AppConfig.apiBaseURL.appending(path: "/api/v1/characters/\(characterID)/call-clips")
        if let stage {
            url.append(queryItems: [URLQueryItem(name: "stage", value: String(stage))])
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 15
        if let token = TokenStore.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await transport.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(CallClips.self, from: data)
    }
}

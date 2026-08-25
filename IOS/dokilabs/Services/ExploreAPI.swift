import Foundation

/// 탐색 탭 카드 = 캐릭터 + 탐색용 프로필 영상 + 신상 + 태그.
/// 백엔드 GET /api/v1/explore 응답과 1:1 대응.
struct ExploreCharacter: Decodable, Identifiable, Equatable {
    let id: Int
    /// 이 회원과의 관계 단계(0~3). 단계 캐시를 채우는 데 쓴다 — 대화방이 없는
    /// 캐릭터도 탐색에서 바로 통화 도전으로 갈 수 있어야 한다.
    let stage: Int?
    /// 통화 버튼을 열어 줄지. 준비가 안 된 캐릭터는 false 다.
    let callEnabled: Bool?
    let name: String?
    let handle: String?
    let gender: String?
    let age: String?
    let job: String?
    let height: String?
    let description: String?
    let hobby: String?
    let likes: String?
    let tmi: String?
    let profileVideoURL: String?
    let profilePhotoURL: String?
    /// 프로필 영상의 화질 목록 {이름: 주소}. 서버가 안 주면 비어 있고, 그러면
    /// `profileVideoURL` 하나로 간다.
    let variants: [String: String]
    let tags: [String]

    enum CodingKeys: String, CodingKey {
        case id, stage, name, handle, gender, age, job, height, description, hobby, likes, tmi, tags
        case variants
        case profileVideoURL = "profile_video_url"
        case profilePhotoURL = "profile_photo_url"
        case callEnabled = "call_enabled"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        handle = try c.decodeIfPresent(String.self, forKey: .handle)
        gender = try c.decodeIfPresent(String.self, forKey: .gender)
        age = try c.decodeIfPresent(String.self, forKey: .age)
        job = try c.decodeIfPresent(String.self, forKey: .job)
        height = try c.decodeIfPresent(String.self, forKey: .height)
        description = try c.decodeIfPresent(String.self, forKey: .description)
        hobby = try c.decodeIfPresent(String.self, forKey: .hobby)
        likes = try c.decodeIfPresent(String.self, forKey: .likes)
        tmi = try c.decodeIfPresent(String.self, forKey: .tmi)
        profileVideoURL = try c.decodeIfPresent(String.self, forKey: .profileVideoURL)
        profilePhotoURL = try c.decodeIfPresent(String.self, forKey: .profilePhotoURL)
        variants = try c.decodeIfPresent([String: String].self, forKey: .variants) ?? [:]
        tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        stage = try c.decodeIfPresent(Int.self, forKey: .stage)
        callEnabled = try c.decodeIfPresent(Bool.self, forKey: .callEnabled)
    }
}

extension ExploreCharacter {
    /// 기존 화면(프로필·채팅·통화 콜백)이 쓰는 로컬 Character로 변환.
    var asCharacter: Character {
        Character(
            id: String(id),
            name: name ?? "",
            handle: handle ?? "",
            desc: description ?? "",
            followers: "",
            posts: 0,
            online: false,
            hue: 0.9,
            callEnabled: callEnabled ?? true
        )
    }

    /// 카드에 붙일 해시태그.
    ///
    /// 서버 tags 가 있으면 그걸 쓰고, 비어 있으면 취미(hobby)에서 뽑는다.
    /// 서버가 tags 를 채우기 시작하면 그쪽이 우선이므로 이 폴백은 자연히 잠든다.
    ///
    /// 취미는 "필름 카메라로 산책 스냅 찍기" 같은 구절이라 그대로 자르면
    /// "#필름 카메라로"처럼 조사가 어정쩡하게 남는다. 구절에서 **온전한 명사
    /// 한 단어**만 골라낸다 — 조사(로/에서/랑…)가 붙은 어절은 조사를 벗겨 쓴다.
    var displayTags: [String] {
        if !tags.isEmpty { return tags }
        guard let hobby, !hobby.isEmpty else { return [] }
        return hobby.split(separator: ",")
            .compactMap { Self.keyword(from: String($0)) }
            .prefix(4)
            .map { $0 }
    }

    /// 구절에서 태그로 쓸 단어 하나를 고른다.
    ///
    /// 규칙은 단순하다: 어절 중 가장 긴 것을 고르고, 흔한 조사가 붙어 있으면 벗긴다.
    /// "야구장 직관" → "야구장", "뮤지컬 보러 가기" → "뮤지컬".
    /// 형태소 분석기가 아니라서 틀릴 수 있지만, 서버 tags 가 채워질 때까지의
    /// 자리채움이라 이 정도로 충분하다.
    private static func keyword(from phrase: String) -> String? {
        let particles = ["으로", "에서", "이랑", "하고", "로", "랑", "와", "과", "의", "에"]
        let words = phrase.split(separator: " ").map(String.init)

        let stripped: [String] = words.map { word in
            for p in particles where word.hasSuffix(p) && word.count > p.count + 1 {
                return String(word.dropLast(p.count))
            }
            return word
        }
        // '보러', '가기', '찍기' 같은 동사 어간은 태그감이 아니다. 명사가 대개
        // 가장 길고 앞쪽에 온다 — 같은 길이면 앞의 것을 고른다.
        let verbish = ["하기", "가기", "찍기", "쓰기", "보기", "타기", "듣기", "만들기", "보러", "먹기"]
        let candidates = stripped.filter { w in !verbish.contains(where: { w.hasSuffix($0) }) }
        return (candidates.isEmpty ? stripped : candidates)
            .max { a, b in a.count == b.count ? false : a.count < b.count }
    }

    /// 지금 회선에 맞는 프로필 영상 주소.
    ///
    /// 기본은 원본이다. 카드 한 장이 7~31MB 라 느린 회선에서는 넘길 때마다 멈추므로,
    /// 그때만 압축본(standard)으로 물러선다. 쇼츠의 `ShortItem.playbackURL` 과 같은 규칙이다.
    @MainActor
    var videoURL: URL? {
        let fallback = profileVideoURL.flatMap { $0.isEmpty ? nil : URL(string: $0) }
        guard !variants.isEmpty else { return fallback }
        let order: [String] = NetworkQuality.shared.level == .high
            ? ["original", "hq", "standard"]
            : ["standard", "hq", "original"]
        for name in order {
            if let raw = variants[name], let url = URL(string: raw) { return url }
        }
        return fallback
    }
}

struct ExploreResponse: Decodable {
    let characters: [ExploreCharacter]
    let nextCursor: String?

    enum CodingKeys: String, CodingKey {
        case characters
        case nextCursor = "next_cursor"
    }
}

enum ExploreAPI {
    /// 탐색 피드를 불러온다. 실패하면 throw(호출부에서 로컬 목업으로 폴백).
    static func fetch(limit: Int = 20, cursor: String? = nil) async throws -> ExploreResponse {
        var url = AppConfig.apiBaseURL.appending(path: "/api/v1/explore")
        var items = [URLQueryItem(name: "limit", value: String(limit))]
        if let cursor { items.append(URLQueryItem(name: "cursor", value: cursor)) }
        url.append(queryItems: items)

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 15
        // 토큰을 싣는다. 안 실으면 서버가 비로그인으로 보고 관계 단계를 전부 0으로
        // 내려주는데, 그 0이 단계 캐시를 덮어서 여자친구가 잠겨 보였다.
        if let token = TokenStore.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(ExploreResponse.self, from: data)
    }

    /// 스와이프 기록(defer·reject). 로그인 토큰 필요. 실패는 무시(베스트에포트).
    static func swipe(characterID: Int, action: String, token: String) async {
        let url = AppConfig.apiBaseURL.appending(path: "/api/v1/explore/\(characterID)/swipe")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["action": action])
        _ = try? await URLSession.shared.data(for: request)
    }
}

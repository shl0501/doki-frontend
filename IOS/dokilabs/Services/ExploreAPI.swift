import Foundation

/// 탐색 탭 카드 = 캐릭터 + 탐색용 프로필 영상 + 신상 + 태그.
/// 백엔드 GET /api/v1/explore 응답과 1:1 대응.
struct ExploreCharacter: Decodable, Identifiable, Equatable {
    let id: Int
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
        case id, name, handle, gender, age, job, height, description, hobby, likes, tmi, tags
        case variants
        case profileVideoURL = "profile_video_url"
        case profilePhotoURL = "profile_photo_url"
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
            hue: 0.9
        )
    }

    /// 카드에 붙일 해시태그.
    ///
    /// 서버 tags 가 아직 전부 비어 있어서, 있으면 그걸 쓰고 없으면 취미(hobby)를
    /// 쉼표로 잘라 태그처럼 쓴다. "필름 카메라로 산책 스냅 찍기" 같은 구절이라
    /// 앞 두 어절만 남겨 태그 길이로 줄인다. 서버가 tags 를 채우기 시작하면
    /// 그쪽이 우선이므로 이 폴백은 자연히 잠든다.
    var displayTags: [String] {
        if !tags.isEmpty { return tags }
        guard let hobby, !hobby.isEmpty else { return [] }
        return hobby.split(separator: ",").prefix(4).map { part in
            part.trimmingCharacters(in: .whitespaces)
                .split(separator: " ").prefix(2).joined(separator: " ")
        }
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

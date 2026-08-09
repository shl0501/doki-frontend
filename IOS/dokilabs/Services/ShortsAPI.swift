import Combine
import Foundation

/// 쇼츠 피드 한 편. 백엔드 GET /api/v1/shorts.
///
/// 영상 파일은 갤러리 게시글이나 프로필 미디어로 이미 올라간 것을 그대로 참조한다
/// (자산 1 : 배치 N). 그래서 video_url 이 gallery/ 나 profile/ 경로로 내려온다.
struct ShortsFeedItem: Decodable, Identifiable, Equatable {
    let id: Int
    let characterID: Int
    let characterName: String?
    let handle: String?
    let profilePhotoURL: String?
    let caption: String?
    let sound: String?
    let videoURL: String?
    let likeCount: Int
    let commentCount: Int
    let liked: Bool

    enum CodingKeys: String, CodingKey {
        case id, caption, sound, liked
        case characterID = "character_id"
        case characterName = "character_name"
        case handle
        case profilePhotoURL = "profile_photo_url"
        case videoURL = "video_url"
        case likeCount = "like_count"
        case commentCount = "comment_count"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        characterID = try c.decodeIfPresent(Int.self, forKey: .characterID) ?? 0
        characterName = try c.decodeIfPresent(String.self, forKey: .characterName)
        handle = try c.decodeIfPresent(String.self, forKey: .handle)
        profilePhotoURL = try c.decodeIfPresent(String.self, forKey: .profilePhotoURL)
        caption = try c.decodeIfPresent(String.self, forKey: .caption)
        sound = try c.decodeIfPresent(String.self, forKey: .sound)
        videoURL = try c.decodeIfPresent(String.self, forKey: .videoURL)
        likeCount = try c.decodeIfPresent(Int.self, forKey: .likeCount) ?? 0
        commentCount = try c.decodeIfPresent(Int.self, forKey: .commentCount) ?? 0
        liked = try c.decodeIfPresent(Bool.self, forKey: .liked) ?? false
    }
}

struct ShortsListResponse: Decodable {
    let shorts: [ShortsFeedItem]
    let nextCursor: String?

    enum CodingKeys: String, CodingKey {
        case shorts
        case nextCursor = "next_cursor"
    }
}

enum ShortsAPI {
    static func fetch(limit: Int = 30, cursor: String? = nil) async throws -> ShortsListResponse {
        var url = AppConfig.apiBaseURL.appending(path: "/api/v1/shorts")
        var query = [URLQueryItem(name: "limit", value: String(limit))]
        if let cursor { query.append(URLQueryItem(name: "cursor", value: cursor)) }
        url.append(queryItems: query)

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 15
        if let token = TokenStore.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(ShortsListResponse.self, from: data)
    }

    /// 좋아요 토글. 실패하면 false를 돌려 UI를 되돌린다.
    @discardableResult
    static func setLiked(shortsID: Int, liked: Bool) async -> Bool {
        await GuestSession.ensure()
        let url = AppConfig.apiBaseURL.appending(path: "/api/v1/shorts/\(shortsID)/like")
        var request = URLRequest(url: url)
        request.httpMethod = liked ? "POST" : "DELETE"
        request.timeoutInterval = 15
        if let token = TokenStore.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        guard let (_, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse else { return false }
        return (200..<300).contains(http.statusCode)
    }
}

/// 쇼츠 목록 화면과 전체화면 플레이어가 같은 목록을 보게 하는 저장소.
///
/// 두 화면이 각자 불러오면 스크롤로 넘어갈 때 순서가 어긋나고, 같은 영상을 두 번 받는다.
/// 서버가 비어 있거나 실패하면 기존 목업으로 떨어져 화면이 비지 않게 한다.
@MainActor
final class ShortsStore: ObservableObject {
    @Published private(set) var items: [ShortItem] = SampleData.shortItems
    @Published private(set) var isLoaded = false

    private var loading = false

    func load() async {
        guard !loading, !isLoaded else { return }
        loading = true
        defer { loading = false }

        guard let response = try? await ShortsAPI.fetch() else { return }
        let mapped = response.shorts.map(ShortItem.init(feed:))
        guard !mapped.isEmpty else { return }
        items = mapped
        isLoaded = true
    }
}

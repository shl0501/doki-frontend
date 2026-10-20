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
    /// "video" 또는 "image". 사진 게시글도 쇼츠로 나오므로, 재생기를 쓸지
    /// 그림 한 장을 그릴지 이 값으로 가른다. 예전 서버는 안 주므로 기본은 video 다.
    let mediaType: String
    /// 원본 크기. 목록을 원본 비율대로 놓는 데 쓴다. 서버가 모르면 nil 이다.
    let width: Int?
    let height: Int?
    /// 목록·그리드용 정지 이미지. 없으면 영상 첫 프레임을 뽑아 쓴다.
    let thumbnailURL: String?
    /// 화질 변형 {이름: URL}. original 은 원본, standard 는 압축본.
    let variants: [String: String]
    let likeCount: Int
    let commentCount: Int
    let liked: Bool
    /// 올린 시각. 프로필에서 게시글과 한 줄로 섞어 세우는 데 쓴다.
    let createdAt: Date?
    // 유료 콘텐츠. 앱은 이 값만 보고 잠금·가격·구매를 그린다 — 유료 편을 더하거나 빼거나
    // 값을 바꿔도 앱을 고칠 일이 없게. 잠겨 있으면 video_url·variants 가 비어 오고
    // thumbnail_url 은 흐린 미리보기다.
    let isPaid: Bool
    let locked: Bool
    let productID: Int?
    let priceVersion: Int?
    let unlockCost: Int?
    /// "ALL" | "ADULT".
    let audienceRating: String

    enum CodingKeys: String, CodingKey {
        case id, caption, sound, liked, locked
        case isPaid = "is_paid"
        case productID = "product_id"
        case priceVersion = "price_version"
        case unlockCost = "unlock_cost"
        case audienceRating = "audience_rating"
        case createdAt = "created_at"
        case characterID = "character_id"
        case characterName = "character_name"
        case handle
        case profilePhotoURL = "profile_photo_url"
        case videoURL = "video_url"
        case mediaType = "media_type"
        case width, height
        case thumbnailURL = "thumbnail_url"
        case variants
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
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt)
        videoURL = try c.decodeIfPresent(String.self, forKey: .videoURL)
        mediaType = try c.decodeIfPresent(String.self, forKey: .mediaType) ?? "video"
        width = try c.decodeIfPresent(Int.self, forKey: .width)
        height = try c.decodeIfPresent(Int.self, forKey: .height)
        thumbnailURL = try c.decodeIfPresent(String.self, forKey: .thumbnailURL)
        variants = try c.decodeIfPresent([String: String].self, forKey: .variants) ?? [:]
        likeCount = try c.decodeIfPresent(Int.self, forKey: .likeCount) ?? 0
        commentCount = try c.decodeIfPresent(Int.self, forKey: .commentCount) ?? 0
        liked = try c.decodeIfPresent(Bool.self, forKey: .liked) ?? false
        isPaid = (try? c.decodeIfPresent(Bool.self, forKey: .isPaid)) ?? false
        locked = (try? c.decodeIfPresent(Bool.self, forKey: .locked)) ?? false
        productID = try? c.decodeIfPresent(Int.self, forKey: .productID)
        priceVersion = try? c.decodeIfPresent(Int.self, forKey: .priceVersion)
        unlockCost = try? c.decodeIfPresent(Int.self, forKey: .unlockCost)
        audienceRating = (try? c.decodeIfPresent(String.self, forKey: .audienceRating)) ?? "ALL"
    }

    /// 아직 안 산 유료 편을 사는 데 필요한 값. 무료·이미 산 편·상품 정보가 모자라면 nil.
    var paidOffer: PaidOffer? {
        PaidOffer(isPaid: isPaid, locked: locked, productID: productID,
                  priceVersion: priceVersion, price: unlockCost)
    }
}

struct ShortsListResponse: Decodable {
    let shorts: [ShortsFeedItem]
    let nextCursor: String?
    /// 게스트라 여기까지만 온 것. 목록 끝에서 가입을 청한다.
    /// 예전 서버는 이 값을 안 주므로 기본은 false 다.
    let guestLimited: Bool

    enum CodingKeys: String, CodingKey {
        case shorts
        case nextCursor = "next_cursor"
        case guestLimited = "guest_limited"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        shorts = try c.decode([ShortsFeedItem].self, forKey: .shorts)
        nextCursor = try c.decodeIfPresent(String.self, forKey: .nextCursor)
        guestLimited = try c.decodeIfPresent(Bool.self, forKey: .guestLimited) ?? false
    }
}

enum ShortsAPI {
    /// `characterID` 를 주면 그 캐릭터의 쇼츠만 온다(서버 필터). 없으면 전체 피드다.
    static func fetch(
        limit: Int = 30, cursor: String? = nil, characterID: Int? = nil
    ) async throws -> ShortsListResponse {
        var url = AppConfig.apiBaseURL.appending(path: "/api/v1/shorts")
        var query = [URLQueryItem(name: "limit", value: String(limit))]
        if let cursor { query.append(URLQueryItem(name: "cursor", value: cursor)) }
        if let characterID {
            query.append(URLQueryItem(name: "character_id", value: String(characterID)))
        }
        if let locale = LocaleStore.contentLocale(for: LocaleStore.preferred) {
            query.append(URLQueryItem(name: "locale", value: locale))
        }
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
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .flexibleISO8601
        return try decoder.decode(ShortsListResponse.self, from: data)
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
    @Published private(set) var items: [ShortItem] = []
    @Published private(set) var isLoaded = false

    @Published private(set) var loading = false
    @Published private(set) var loadError = false
    private var loadedLocale: String?

    /// 이미 걸러 온 목록으로 채운다(프로필 영상 탭처럼 화면이 직접 받아 온 경우).
    ///
    /// 전체화면 플레이어는 저장소를 통해서만 목록을 본다. 이게 없으면 플레이어가
    /// 스스로 전체 피드를 다시 불러와, 프로필에서 연 영상이 남의 영상으로 이어진다.
    func seed(_ newItems: [ShortItem]) {
        items = newItems
        loadedLocale = LocaleStore.preferred
        nextCursor = nil
        hasMore = false
        isLoaded = true
    }

    /// 다음 장을 가리키는 커서. nil 이면 더 없다.
    private var nextCursor: String?
    private let fetch: (Int, String?) async throws -> ShortsListResponse

    init(fetch: @escaping (Int, String?) async throws -> ShortsListResponse = { limit, cursor in
        try await ShortsAPI.fetch(limit: limit, cursor: cursor)
    }) {
        self.fetch = fetch
    }
    /// 게스트라 목록이 잘렸다. 마지막 편 뒤에 가입 안내를 세운다.
    private(set) var guestLimited = false
    /// 다음 장이 남아 있는지. 목록 끝에 닿았을 때 더 부를지 판단한다.
    private(set) var hasMore = true

    /// 한 번에 받아 오는 개수.
    ///
    /// 27편을 한꺼번에 받으면 썸네일 요청도 한꺼번에 뜨고, 화면에 보이지도 않는 아래쪽
    /// 칸까지 회선을 나눠 쓴다. 첫 화면에 보이는 만큼(3열 × 4줄)만 받고 스크롤하면
    /// 이어 받는다.
    private static let pageSize = 12

    func load() async {
        guard !loading, !isLoaded else { return }
        let requestedLocale = LocaleStore.preferred
        await fetchPage(reset: true)
        guard !Task.isCancelled, requestedLocale == LocaleStore.preferred else { return }
        isLoaded = true
        loadedLocale = requestedLocale
    }

    /// 설정에서 언어를 바꿨다면 화면에 남은 이전 언어 캡션을 다시 받는다.
    func loadForSelectedLocale() async {
        while loading {
            guard !Task.isCancelled else { return }
            try? await Task.sleep(for: .milliseconds(50))
        }
        let locale = LocaleStore.preferred
        if loadedLocale != nil && loadedLocale != locale {
            items = []
            nextCursor = nil
            hasMore = true
            isLoaded = false
        }
        await load()
    }

    func setLiked(_ id: Int, liked: Bool) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].isLiked = liked
    }

    /// 산 뒤 그 편만 다시 받아 바꿔 끼운다. 목록 위치는 그대로다.
    ///
    /// 캐릭터 단위로 다시 받아 id 로 찾는다(한 편 조회 API 가 없다). 못 찾으면 false.
    @discardableResult
    func refreshItem(id: Int, characterID: Int) async -> Bool {
        do {
            let response = try await ShortsAPI.fetch(limit: 50, characterID: characterID)
            guard let fresh = response.shorts.first(where: { $0.id == id }),
                  let index = items.firstIndex(where: { $0.id == id }) else { return false }
            items[index] = ShortItem(feed: fresh)
            return true
        } catch {
            AppTrace.record(error, context: "숏츠 한 편 다시 받기 id=\(id)")
            return false
        }
    }

    /// 목록 끝이 보이면 다음 장을 받는다.
    func loadMore() async {
        guard !loading, hasMore, nextCursor != nil else { return }
        await fetchPage(reset: false)
    }

    func retry() async {
        guard !loading else { return }
        await fetchPage(reset: items.isEmpty)
    }

    private func fetchPage(reset: Bool) async {
        loading = true
        loadError = false
        defer { loading = false }

        let response: ShortsListResponse
        do {
            response = try await fetch(Self.pageSize, reset ? nil : nextCursor)
        } catch {
            if Task.isCancelled { return }
            loadError = true
            // 실패하면 그리드가 빈 채로 남는다. 서버가 비어 있는 것과 구분이 안 되므로 남긴다.
            AppTrace.record(error, context: "숏츠 피드 reset=\(reset)")
            return
        }

        let mapped = response.shorts.map(ShortItem.init(feed:))
        if reset {
            items = mapped
        } else {
            // 같은 항목이 두 번 들어오지 않게 거른다(서버 순서가 흔들려도 안전하게).
            let known = Set(items.map(\.id))
            items += mapped.filter { !known.contains($0.id) }
        }
        nextCursor = response.nextCursor
        hasMore = response.nextCursor != nil && !mapped.isEmpty
        // 게스트는 여기까지다. 마지막 편을 넘기면 가입을 청한다.
        guestLimited = response.guestLimited
    }
}

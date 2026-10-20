import Foundation

/// 캐릭터 게시글 1개. 백엔드 GET /api/v1/characters/{id}/gallery.
struct GalleryPost: Decodable, Identifiable, Equatable {
    let id: Int
    let caption: String?
    let mediaURLs: [String]
    /// mediaURLs 와 같은 순서의 타입("image" | "video"). 없으면 전부 이미지로 본다.
    let mediaTypes: [String]
    /// 그리드용 축소본. 상세는 mediaURLs 의 원본을 쓴다.
    let thumbURLs: [String]
    let likeCount: Int
    let liked: Bool
    /// 올린 시각. 프로필에서 숏츠와 한 줄로 섞어 세우는 데 쓴다.
    let createdAt: Date?
    /// 누구까지 볼 수 있는 글인지.
    ///
    /// 서버에 아직 이 필드가 없다. 없으면 전체 공개로 읽는다 — 못 받았다고 비공개로
    /// 취급하면 멀쩡한 글이 통째로 잠긴 탭에 갇힌다.
    let visibility: Visibility
    // 유료 게시글. 숏츠와 같은 상품이라 한 번 사면 양쪽이 같이 열린다.
    // 잠겨 있으면 media_urls 가 비어 오고 thumb_urls 는 흐린 미리보기다.
    let isPaid: Bool
    let locked: Bool
    let productID: Int?
    let priceVersion: Int?
    let unlockCost: Int?
    /// 같은 미디어의 숏츠 id. 산 뒤 숏츠 쪽도 다시 받을 때 쓴다.
    let shortsID: Int?
    let audienceRating: String

    enum Visibility: String, Decodable {
        /// 누구나.
        case published = "public"
        /// 여자친구가 된 사람만.
        case girlfriend
    }

    enum CodingKeys: String, CodingKey {
        case id, caption, liked, visibility, locked
        case isPaid = "is_paid"
        case productID = "product_id"
        case priceVersion = "price_version"
        case unlockCost = "unlock_cost"
        case shortsID = "shorts_id"
        case audienceRating = "audience_rating"
        case createdAt = "created_at"
        case mediaURLs = "media_urls"
        case mediaTypes = "media_types"
        case thumbURLs = "thumb_urls"
        case likeCount = "like_count"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        caption = try c.decodeIfPresent(String.self, forKey: .caption)
        mediaURLs = try c.decodeIfPresent([String].self, forKey: .mediaURLs) ?? []
        mediaTypes = try c.decodeIfPresent([String].self, forKey: .mediaTypes) ?? []
        thumbURLs = try c.decodeIfPresent([String].self, forKey: .thumbURLs) ?? []
        likeCount = try c.decodeIfPresent(Int.self, forKey: .likeCount) ?? 0
        liked = try c.decodeIfPresent(Bool.self, forKey: .liked) ?? false
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt)
        // 모르는 값이 와도 전체 공개로 떨어뜨린다. 새 등급이 생겼을 때 화면이 비는 것보다
        // 낫고, 어차피 잠긴 탭은 서버가 girlfriend 라고 명시한 것만 받는다.
        visibility = (try? c.decodeIfPresent(Visibility.self, forKey: .visibility)) ?? .published
        isPaid = (try? c.decodeIfPresent(Bool.self, forKey: .isPaid)) ?? false
        locked = (try? c.decodeIfPresent(Bool.self, forKey: .locked)) ?? false
        productID = try? c.decodeIfPresent(Int.self, forKey: .productID)
        priceVersion = try? c.decodeIfPresent(Int.self, forKey: .priceVersion)
        unlockCost = try? c.decodeIfPresent(Int.self, forKey: .unlockCost)
        shortsID = try? c.decodeIfPresent(Int.self, forKey: .shortsID)
        audienceRating = (try? c.decodeIfPresent(String.self, forKey: .audienceRating)) ?? "ALL"
    }

    /// 아직 안 산 유료 글을 사는 데 필요한 값. 무료·이미 산 글·상품 정보가 모자라면 nil.
    var paidOffer: PaidOffer? {
        PaidOffer(isPaid: isPaid, locked: locked, productID: productID,
                  priceVersion: priceVersion, price: unlockCost)
    }

    /// 잠긴 글의 흐린 미리보기(서버가 만든 것). 원본 주소가 없을 때 격자·시트가 쓴다.
    var lockedPreviewURL: URL? { thumbURLs.first.flatMap(URL.init(string:)) }

    var isGirlfriendOnly: Bool { visibility == .girlfriend }

    /// 게시글에 담긴 미디어 한 장. 그리드와 뷰어가 같은 값을 본다.
    struct Item: Identifiable, Equatable {
        let url: URL
        let isVideo: Bool
        var id: String { url.absoluteString }
    }

    var items: [Item] {
        mediaURLs.enumerated().compactMap { offset, raw in
            guard let url = URL(string: raw) else { return nil }
            let type = offset < mediaTypes.count ? mediaTypes[offset] : "image"
            return Item(url: url, isVideo: type == "video")
        }
    }

    /// 그리드에 쓸 대표 미디어(첫 장). 축소본이 있으면 그걸 가리킨다.
    ///
    /// 축소본이 **그림**이면 영상 게시글이라도 `isVideo` 를 내려놓는다. 서버가 영상에도
    /// thumb 을 만들어 주는데, 여기서 원본 종류만 보고 영상이라고 표시하면 화면이 정지된
    /// 플레이어를 그려 검은 칸이 된다(영상만 있는 게시글이 까맣게 나오던 이유다).
    var thumbnail: Item? {
        guard let first = items.first else { return nil }
        guard let small = thumbURLs.first.flatMap(URL.init(string:)) else { return first }
        return Item(url: small, isVideo: first.isVideo && Self.isVideoFile(small))
    }
    var thumbnailURL: URL? { thumbnail?.url }

    private static let videoExtensions: Set<String> = ["mp4", "mov", "m4v", "webm"]

    private static func isVideoFile(_ url: URL) -> Bool {
        videoExtensions.contains(url.pathExtension.lowercased())
    }
}

struct GalleryListResponse: Decodable {
    let items: [GalleryPost]
    let nextCursor: String?

    enum CodingKeys: String, CodingKey {
        case items
        case nextCursor = "next_cursor"
    }
}

enum GalleryAPI {
    static func fetch(characterID: Int, limit: Int = 30) async throws -> [GalleryPost] {
        var url = AppConfig.apiBaseURL
            .appending(path: "/api/v1/characters/\(characterID)/gallery")
        var query = [URLQueryItem(name: "limit", value: String(limit))]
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
        return try decoder.decode(GalleryListResponse.self, from: data).items
    }

    /// 좋아요 토글. 나중에 '좋아요한 게시글' 모아보기의 근거가 되는 기록이라
    /// 화면에 수를 보여주지 않아도 서버에는 남긴다. 실패하면 false를 돌려 UI를 되돌린다.
    @discardableResult
    static func setLiked(galleryID: Int, liked: Bool) async -> Bool {
        await GuestSession.ensure()
        let url = AppConfig.apiBaseURL.appending(path: "/api/v1/gallery/\(galleryID)/like")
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

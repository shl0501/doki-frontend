import Foundation

/// 캐릭터 게시글 1개. 백엔드 GET /api/v1/characters/{id}/gallery.
struct GalleryPost: Decodable, Identifiable, Equatable {
    let id: Int
    let caption: String?
    let mediaURLs: [String]
    let likeCount: Int
    let liked: Bool

    enum CodingKeys: String, CodingKey {
        case id, caption, liked
        case mediaURLs = "media_urls"
        case likeCount = "like_count"
    }

    /// 그리드에 쓸 대표 이미지(첫 장).
    var thumbnailURL: URL? { mediaURLs.first.flatMap(URL.init(string:)) }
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
        url.append(queryItems: [URLQueryItem(name: "limit", value: String(limit))])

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
        return try JSONDecoder().decode(GalleryListResponse.self, from: data).items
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

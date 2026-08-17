import Foundation

/// 내가 좋아요한 쇼츠 한 편.
struct LikedShort: Decodable, Identifiable, Equatable {
    let id: Int
    let characterID: Int
    let characterName: String?
    let caption: String?
    let thumbURL: String?

    var thumb: URL? { thumbURL.flatMap(URL.init(string:)) }

    enum CodingKeys: String, CodingKey {
        case id, caption
        case characterID = "character_id"
        case characterName = "character_name"
        case thumbURL = "thumb_url"
    }
}

/// 내가 좋아요한 게시글에 들어 있던 사진·영상 한 장.
///
/// 게시글 단위가 아니라 미디어 단위다 — MY 탭은 "좋아한 사진·영상"을 훑는 자리라
/// 캡션이나 묶음 구조가 필요 없다.
struct LikedGalleryMedia: Decodable, Identifiable, Equatable {
    let galleryID: Int
    let characterID: Int
    let isVideo: Bool
    let thumbURL: String?
    let fullURL: String?

    var id: String { "\(galleryID)-\(thumbURL ?? fullURL ?? "")" }
    var thumb: URL? { thumbURL.flatMap(URL.init(string:)) }
    var full: URL? { fullURL.flatMap(URL.init(string:)) }

    enum CodingKeys: String, CodingKey {
        case galleryID = "gallery_id"
        case characterID = "character_id"
        case isVideo = "is_video"
        case thumbURL = "thumb_url"
        case fullURL = "url"
    }
}

enum LikesAPI {
    static func shorts() async throws -> [LikedShort] {
        struct Response: Decodable { let items: [LikedShort] }
        return try await get(path: "/api/v1/members/me/likes/shorts", as: Response.self).items
    }

    static func gallery() async throws -> [LikedGalleryMedia] {
        struct Response: Decodable { let items: [LikedGalleryMedia] }
        return try await get(path: "/api/v1/members/me/likes/gallery", as: Response.self).items
    }

    /// 좋아요 목록은 로그인한 사람의 것이라 토큰이 필요하다.
    /// 게스트 세션이라도 있어야 하므로 먼저 확보한다.
    private static func get<T: Decodable>(path: String, as type: T.Type) async throws -> T {
        await GuestSession.ensure()

        var request = URLRequest(url: AppConfig.apiBaseURL.appending(path: path))
        request.timeoutInterval = 15
        if let token = TokenStore.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard
            let http = response as? HTTPURLResponse,
            (200..<300).contains(http.statusCode)
        else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(T.self, from: data)
    }
}

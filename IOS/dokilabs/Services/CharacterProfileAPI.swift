import Foundation

/// 캐릭터 프로필 상세. 백엔드 GET /api/v1/characters/{id} 응답과 1:1 대응.
/// 프로필 슬롯 미디어(ADR-0010)는 탐색 피드와 같은 파일을 가리킨다.
struct CharacterProfileDetail: Decodable, Equatable {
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
    let galleryCount: Int
    let isFollowing: Bool?
    let profilePhotoURL: String?
    let profileVideoURL: String?

    enum CodingKeys: String, CodingKey {
        case id, name, handle, gender, age, job, height, description, hobby, likes, tmi
        case galleryCount = "gallery_count"
        case isFollowing = "is_following"
        case profilePhotoURL = "profile_photo_url"
        case profileVideoURL = "profile_video_url"
    }

    var photoURL: URL? { profilePhotoURL.flatMap(URL.init(string:)) }
    var videoURL: URL? { profileVideoURL.flatMap(URL.init(string:)) }
}

enum CharacterProfileAPI {
    /// 캐릭터 프로필 상세를 불러온다. 실패 시 throw(호출부에서 로컬 폴백 유지).
    static func fetch(characterID: Int) async throws -> CharacterProfileDetail {
        let url = AppConfig.apiBaseURL.appending(path: "/api/v1/characters/\(characterID)")
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 15

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(CharacterProfileDetail.self, from: data)
    }
}

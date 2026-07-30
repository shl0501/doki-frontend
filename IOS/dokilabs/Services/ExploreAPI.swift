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
    let tags: [String]

    enum CodingKeys: String, CodingKey {
        case id, name, handle, gender, age, job, height, description, hobby, likes, tmi, tags
        case profileVideoURL = "profile_video_url"
        case profilePhotoURL = "profile_photo_url"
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

    var videoURL: URL? {
        guard let profileVideoURL, !profileVideoURL.isEmpty else { return nil }
        return URL(string: profileVideoURL)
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

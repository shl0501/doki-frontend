import Foundation

/// 캐릭터 프로필 상세. 백엔드 GET /api/v1/characters/{id} 응답과 1:1 대응.
/// 프로필 슬롯 미디어(ADR-0010)는 탐색 피드와 같은 파일을 가리킨다.
/// 통화에서 고를 수 있는 단계 하나.
///
/// 이름과 잠금 여부를 **서버가 준다.** 예전에는 앱이 이름 배열을 들고 있었는데
/// 항목이 3개뿐이라 이하은의 특전(4단계)은 표시할 이름이 없었다.
/// 통화에 들어가기 전 넘겨 읽는 소개 한 장.
///
/// 서버가 장 단위로 내려준다. 문구만 고치는 일이 앱 배포를 기다리지 않게 하려고
/// 앱 안에 박아 두지 않았다 — 비어 있으면 예전처럼 `story` 로 떨어진다.
struct StageIntroPage: Decodable, Equatable, Identifiable {
    let page: Int
    let title: String
    /// 제목 아래 한 줄. 없는 장이 더 많다.
    let body: String?
    /// 이 장에 깔 사진. 없으면 그 단계 사진을 쓴다.
    let image: String?

    var id: Int { page }
    var imageURL: URL? { image.flatMap(URL.init(string:)) }
}

/// 웹툰 인트로의 패널 한 칸(독백·사진·전환).
///
/// 앱은 패널을 순서대로 그리는 렌더러다 — **모르는 `type` 은 조용히 건너뛴다**.
/// 서버가 종류를 늘려도 구버전 앱이 깨지지 않게 하는 계약이라, enum 으로 좁혀 두지 않는다.
struct StageIntroPanel: Decodable, Equatable, Identifiable {
    let no: Int
    /// MONOLOGUE(속마음 말풍선) · PHOTO(사진+캡션) · TRANSITION(전환 라인). 늘어날 수 있다.
    let type: String
    /// 독백·전환의 본문, 사진의 캡션. 줄바꿈 `\n` 포함.
    let text: String?
    let image: String?

    var id: Int { no }
    var imageURL: URL? { image.flatMap(URL.init(string:)) }
}

struct CallStageOption: Decodable, Identifiable, Equatable {
    let index: Int
    let label: String
    /// relationship = 관계 단계 · bonus = 특전
    let kind: String
    let unlocked: Bool
    let previewURL: String?
    /// 그 단계의 사진. 캐러셀은 이걸 쓴다 — 카드 여러 장이 동시에 뜨는 자리라
    /// 영상을 틀면 통화 영상과 디코더를 다툰다.
    let photoURL: String?

    /// 이 단계의 이야기(서버 글). 없으면 앱이 제 안의 기본 문구로 떨어진다.
    let story: String?
    // `opening`/`opening_audio` 는 더 이상 읽지 않는다 — 첫 마디는 텍스트·소리 모두 통화 스트림
    // (`opening:stream` 의 output_ready) 으로 온다. 구버전 서버가 내려줘도 무시된다.
    /// 넘겨 읽는 소개. 비어 있으면 `story` 로 떨어진다.
    /// 옵셔널인 이유는 구버전 서버 때문이다 — 키가 없으면 디코딩 전체가 깨진다.
    let intro: [StageIntroPage]?
    /// 웹툰 인트로(독백+사진). 있으면 `intro` 대신 이걸 그린다 — 서버가 채우는 순간 전환된다.
    let introPanels: [StageIntroPanel]?

    var id: Int { index }
    var isBonus: Bool { kind == "bonus" }
    var preview: URL? { previewURL.flatMap(URL.init(string:)) }
    var photo: URL? { photoURL.flatMap(URL.init(string:)) }
    var introPages: [StageIntroPage] { (intro ?? []).sorted { $0.page < $1.page } }
    var panels: [StageIntroPanel] { (introPanels ?? []).sorted { $0.no < $1.no } }

    enum CodingKeys: String, CodingKey {
        case index, label, kind, unlocked
        case previewURL = "preview_url"
        case photoURL = "photo_url"
        case story, intro
        case introPanels = "intro_panels"
    }
}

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
    /// 관계 단계별 미리보기 영상(ADR-0016). 키는 단계 번호 문자열("1"·"2"·"3").
    ///
    /// 프로필 영상과 다른 자산이 아니다 — 한 파일을 `explore_video`·`stage_preview` 두 슬롯에
    /// 같이 걸어 두므로 보통 1단계 영상이 곧 프로필 영상이다. 단계가 오르면 의상·장소가
    /// 통째로 바뀐 다음 편으로 갈린다.
    let stagePreviewURLs: [String: String]
    /// 이 회원과 이 캐릭터의 관계 단계(0..3).
    let stage: Int
    /// 실제로 세트가 있어 통화를 걸 수 있는 단계. 서버가 클립 수를 보고 거른 것이라
    /// 1·2·3 이 늘 있다고 가정하면 안 된다 — 세트가 하나뿐인 캐릭터도 있고,
    /// 관계 단계가 아닌 별도 세트(4)가 붙은 캐릭터도 있다.
    let availableStages: [Int]
    /// 이름·잠금까지 담긴 단계 목록. 서버가 안 주면 비어 있다(구버전 호환).
    let stages: [CallStageOption]
    /// 통화 버튼을 열어 줄지. 영상 세트나 대화 콘텐츠가 아직 없는 캐릭터는 false 다.
    let callEnabled: Bool

    enum CodingKeys: String, CodingKey {
        case id, name, handle, gender, age, job, height, description, hobby, likes, tmi
        case galleryCount = "gallery_count"
        case isFollowing = "is_following"
        case profilePhotoURL = "profile_photo_url"
        case profileVideoURL = "profile_video_url"
        case stagePreviewURLs = "stage_preview_urls"
        case stage
        case callEnabled = "call_enabled"
        case availableStages = "available_stages"
        case stages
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
        galleryCount = try c.decodeIfPresent(Int.self, forKey: .galleryCount) ?? 0
        isFollowing = try c.decodeIfPresent(Bool.self, forKey: .isFollowing)
        profilePhotoURL = try c.decodeIfPresent(String.self, forKey: .profilePhotoURL)
        profileVideoURL = try c.decodeIfPresent(String.self, forKey: .profileVideoURL)
        stagePreviewURLs = try c.decodeIfPresent([String: String].self, forKey: .stagePreviewURLs) ?? [:]
        stage = try c.decodeIfPresent(Int.self, forKey: .stage) ?? 0
        availableStages = try c.decodeIfPresent([Int].self, forKey: .availableStages) ?? []
        stages = try c.decodeIfPresent([CallStageOption].self, forKey: .stages) ?? []
        callEnabled = try c.decodeIfPresent(Bool.self, forKey: .callEnabled) ?? true
    }

    var photoURL: URL? { profilePhotoURL.flatMap(URL.init(string:)) }
    var videoURL: URL? { profileVideoURL.flatMap(URL.init(string:)) }

    /// 그 단계의 미리보기 영상. 없으면 1단계에 한해 프로필 영상으로 대신한다
    /// — 둘은 원래 같은 자산이라 대신 틀어도 다른 단계인 척하는 일이 없다.
    func stagePreviewURL(stage: Int) -> URL? {
        if let raw = stagePreviewURLs[String(stage)], let url = URL(string: raw) {
            return url
        }
        return stage == 1 ? videoURL : nil
    }
}

enum CharacterProfileAPI {
    static func makeRequest(
        baseURL: URL = AppConfig.apiBaseURL,
        characterID: Int,
        accessToken: String? = TokenStore.accessToken
    ) -> URLRequest {
        var request = URLRequest(
            url: baseURL.appending(path: "/api/v1/characters/\(characterID)"),
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: 15
        )
        request.httpMethod = "GET"
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        if let accessToken {
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    /// 캐릭터 프로필 상세를 불러온다. 실패 시 throw(호출부에서 로컬 폴백 유지).
    static func fetch(characterID: Int) async throws -> CharacterProfileDetail {
        let request = makeRequest(characterID: characterID)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(CharacterProfileDetail.self, from: data)
    }
}

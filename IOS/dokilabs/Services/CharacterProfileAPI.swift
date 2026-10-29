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
struct StageIntroChoice: Decodable, Equatable, Identifiable {
    let id: String
    let text: String
    let response: String
    let responseType: String?
    enum CodingKeys: String, CodingKey {
        case id, text, response
        case responseType = "response_type"
    }
}

struct StageIntroPresentation: Decodable, Equatable {
    let title: String
    let subtitle: String
    let relationship: String
    let place: String
    let time: String
    let prologuePanelNos: [Int]
    /// `"photo_chat"` 이면 사진 채팅 화면(PhotoChatStoryView)으로 그린다. 없으면 예전 화면.
    var layout: String? = nil
    /// 마지막에 그녀가 처음 건네는 한마디. 없으면 건너뛴다.
    var endingLine: String? = nil
    /// 화면 속도(ms) 덮어쓰기. 모르는 키는 무시한다(PhotoChatTiming).
    var timing: [String: Int]? = nil
    enum CodingKeys: String, CodingKey {
        case title, subtitle, relationship, place, time, layout, timing
        case prologuePanelNos = "prologue_panel_nos"
        case endingLine = "ending_line"
    }
}

extension StageIntroPresentation {
    /// 새로 붙은 선택 칸(layout·ending_line·timing)은 모양이 틀려도 디코딩 전체를 깨지 않는다
    /// — 패널 하나가 깨지면 그 스테이지 인트로가 통째로 사라지기 때문이다.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = try c.decode(String.self, forKey: .title)
        subtitle = try c.decode(String.self, forKey: .subtitle)
        relationship = try c.decode(String.self, forKey: .relationship)
        place = try c.decode(String.self, forKey: .place)
        time = try c.decode(String.self, forKey: .time)
        prologuePanelNos = try c.decode([Int].self, forKey: .prologuePanelNos)
        layout = try? c.decodeIfPresent(String.self, forKey: .layout)
        endingLine = try? c.decodeIfPresent(String.self, forKey: .endingLine)
        if let raw = try? c.decodeIfPresent([String: Double].self, forKey: .timing) {
            timing = raw.compactMapValues { $0.isFinite && $0 >= 0 ? Int($0) : nil }
        }
    }
}

struct StageIntroPanel: Decodable, Equatable, Identifiable {
    let no: Int
    /// MONOLOGUE · PHOTO · TRANSITION · MESSAGE · CHOICE · ARRIVAL. 늘어날 수 있다.
    let type: String
    /// 독백·전환의 본문, 사진의 캡션. 줄바꿈 `\n` 포함.
    let text: String?
    let image: String?

    var presentation: StageIntroPresentation? = nil
    var choices: [StageIntroChoice]? = nil
    var label: String? = nil
    var actionText: String? = nil
    /// PHOTO 에만 온다: 이 사진이 그녀의 카톡 프로필 사진이다(photo_chat 의 프로필 훔쳐보기).
    var profile: StageIntroPanelProfile? = nil
    enum CodingKeys: String, CodingKey {
        case no, type, text, image, choices, label, presentation, profile
        case actionText = "action_text"
    }

    var id: Int { no }
    var imageURL: URL? { image.flatMap(URL.init(string:)) }
    /// 프로필 사진 패널인가. 장면 사진 목록에 넣지 않는다.
    var isProfilePhoto: Bool { type == "PHOTO" && profile != nil }
}

extension StageIntroPanel {
    /// `profile` 은 새로 붙은 선택 칸이라 모양이 틀려도(이름 없음·문자열 아님) nil 로 떨어지고 패널은 살린다.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        no = try c.decode(Int.self, forKey: .no)
        type = try c.decode(String.self, forKey: .type)
        text = try c.decodeIfPresent(String.self, forKey: .text)
        image = try c.decodeIfPresent(String.self, forKey: .image)
        presentation = try c.decodeIfPresent(StageIntroPresentation.self, forKey: .presentation)
        choices = try c.decodeIfPresent([StageIntroChoice].self, forKey: .choices)
        label = try c.decodeIfPresent(String.self, forKey: .label)
        actionText = try c.decodeIfPresent(String.self, forKey: .actionText)
        profile = try? c.decodeIfPresent(StageIntroPanelProfile.self, forKey: .profile)
    }
}

/// 프로필 사진 패널의 이름·상태 메시지. `name` 필수, `status` 선택.
struct StageIntroPanelProfile: Decodable, Equatable {
    let name: String
    var status: String? = nil
    enum CodingKeys: String, CodingKey { case name, status }

    init(name: String, status: String? = nil) {
        self.name = name
        self.status = status
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let name = try c.decode(String.self, forKey: .name).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .name, in: c, debugDescription: "profile.name 이 비었다")
        }
        self.name = name
        let status = (try? c.decodeIfPresent(String.self, forKey: .status))?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.status = status?.isEmpty == false ? status : nil
    }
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

/// 프로필 카드의 "가까워지면 알게 되는 이야기" 한 줄.
///
/// 잠긴 항목은 서버가 글을 아예 안 준다(`text == nil`, `locked == true`).
/// `revealStage`(1...3) 는 그 줄이 열리려면 끝내야 하는 관계 단계다.
struct CharacterTMIItem: Decodable, Equatable {
    let text: String?
    let revealStage: Int
    let locked: Bool

    enum CodingKeys: String, CodingKey {
        case text, locked
        case revealStage = "reveal_stage"
    }

    init(text: String?, revealStage: Int, locked: Bool) {
        self.text = text
        self.revealStage = revealStage
        self.locked = locked
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        text = try c.decodeIfPresent(String.self, forKey: .text)
        revealStage = try c.decodeIfPresent(Int.self, forKey: .revealStage) ?? 0
        locked = try c.decodeIfPresent(Bool.self, forKey: .locked) ?? false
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
    // 프로필 카드용 필드. 구버전 서버는 키를 안 주므로 전부 옵셔널/기본값이다.
    let mbti: String?
    /// 쉼표로 이어 붙인 한 줄("떡볶이, 젤리"). 그대로 보여 준다.
    let favoriteFoods: String?
    let favoriteDrink: String?
    let dislikes: String?
    let idealDate: String?
    let everydayHabit: String?
    /// 단계별로 열리는 TMI. 비어 있으면 예전 `tmi` 한 줄로 떨어진다(`tmiRows`).
    let tmiItems: [CharacterTMIItem]
    /// "ko" | "en" | "ja". 화면에는 쓰지 않는다.
    let contentLocale: String?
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
    /// 이 캐릭터와 통화할 수 있는 콘텐츠 언어(ko·en·ja·hi·es). 그 언어 목소리와 게시된 대화 콘텐츠가 둘 다 있는 언어다.
    /// 지금 화면 언어가 없으면 통화 시작이 409 로 거절되므로, 연결 화면을 열기 전에 언어 안내를 띄운다.
    /// nil 이면 언어로 막지 않는다(구버전 서버·chat-svc 로 넘기지 않은 캐릭터).
    let callLocales: [String]?

    enum CodingKeys: String, CodingKey {
        case id, name, handle, gender, age, job, height, description, hobby, likes, tmi, mbti, dislikes
        case favoriteFoods = "favorite_foods"
        case favoriteDrink = "favorite_drink"
        case idealDate = "ideal_date"
        case everydayHabit = "everyday_habit"
        case tmiItems = "tmi_items"
        case contentLocale = "content_locale"
        case galleryCount = "gallery_count"
        case isFollowing = "is_following"
        case profilePhotoURL = "profile_photo_url"
        case profileVideoURL = "profile_video_url"
        case stagePreviewURLs = "stage_preview_urls"
        case stage
        case callEnabled = "call_enabled"
        case callLocales = "call_locales"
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
        mbti = try c.decodeIfPresent(String.self, forKey: .mbti)
        favoriteFoods = try c.decodeIfPresent(String.self, forKey: .favoriteFoods)
        favoriteDrink = try c.decodeIfPresent(String.self, forKey: .favoriteDrink)
        dislikes = try c.decodeIfPresent(String.self, forKey: .dislikes)
        idealDate = try c.decodeIfPresent(String.self, forKey: .idealDate)
        everydayHabit = try c.decodeIfPresent(String.self, forKey: .everydayHabit)
        tmiItems = try c.decodeIfPresent([CharacterTMIItem].self, forKey: .tmiItems) ?? []
        contentLocale = try c.decodeIfPresent(String.self, forKey: .contentLocale)
        galleryCount = try c.decodeIfPresent(Int.self, forKey: .galleryCount) ?? 0
        isFollowing = try c.decodeIfPresent(Bool.self, forKey: .isFollowing)
        profilePhotoURL = try c.decodeIfPresent(String.self, forKey: .profilePhotoURL)
        profileVideoURL = try c.decodeIfPresent(String.self, forKey: .profileVideoURL)
        stagePreviewURLs = try c.decodeIfPresent([String: String].self, forKey: .stagePreviewURLs) ?? [:]
        stage = try c.decodeIfPresent(Int.self, forKey: .stage) ?? 0
        availableStages = try c.decodeIfPresent([Int].self, forKey: .availableStages) ?? []
        stages = try c.decodeIfPresent([CallStageOption].self, forKey: .stages) ?? []
        callEnabled = try c.decodeIfPresent(Bool.self, forKey: .callEnabled) ?? true
        callLocales = try c.decodeIfPresent([String].self, forKey: .callLocales)
    }

    /// 프로필 카드에 그릴 TMI 줄.
    ///
    /// `tmi_items` 가 있으면 그것을, 없으면 예전 `tmi` 한 줄을 열린 줄 하나로 쓴다.
    /// 열려 있는데 글이 빈 줄은 그릴 게 없어 뺀다.
    var tmiRows: [CharacterTMIItem] {
        let rows = tmiItems.filter { item in
            item.locked || !(item.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        if !rows.isEmpty { return rows }
        if tmiItems.isEmpty,
           let legacy = tmi?.trimmingCharacters(in: .whitespacesAndNewlines), !legacy.isEmpty {
            return [CharacterTMIItem(text: legacy, revealStage: 0, locked: false)]
        }
        return []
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

    /// 그 단계의 사진. 단계를 모르거나 그 단계에 사진이 없으면 nil 이다.
    ///
    /// **프로필 사진으로 대신하지 않는다.** 프로필 사진은 단계와 무관한 한 장이라
    /// 의상·장소가 지금 단계와 다르다. 통화 첫 프레임 전에 그게 깔리면 "다른 단계가
    /// 잠깐 떴다"로 보인다 — 차라리 검은 화면이 낫다. 연결 화면처럼 인물만 알아보면
    /// 되는 자리는 부르는 쪽이 `?? photoURL` 로 직접 떨어뜨린다.
    func stagePhotoURL(stage: Int?) -> URL? {
        guard let stage else { return nil }
        return stages.first { $0.index == stage }?.photo
    }
}

enum CharacterProfileAPI {
    static func makeRequest(
        baseURL: URL = AppConfig.apiBaseURL,
        characterID: Int,
        accessToken: String? = TokenStore.accessToken,
        locale: String = LocaleStore.preferred
    ) -> URLRequest {
        let contentLocale = LocaleStore.contentLocale(for: locale)
        let query = contentLocale.map { [URLQueryItem(name: "locale", value: $0)] } ?? []
        var request = URLRequest(
            url: baseURL.appending(path: "/api/v1/characters/\(characterID)").appending(queryItems: query),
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

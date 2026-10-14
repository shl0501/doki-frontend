import SwiftUI

struct Post: Identifiable {
    let id: Int
    let characterName: String
    let time: String
    let imageNames: [String]
    let text: String?
    var liked: Bool
    var likes: Int

    var displayLikes: Int { liked ? likes + 1 : likes }
}

struct Character: Identifiable, Hashable {
    let id: String
    let name: String
    let handle: String
    let desc: String
    let followers: String
    let posts: Int
    let online: Bool
    let hue: Double
    /// 통화 버튼을 열어 줄지. 영상 세트나 대화 콘텐츠가 아직 없는 캐릭터는 false 다.
    /// 서버가 정본이고, 값을 모르는 자리에서는 열어 둔다(서버가 다시 막는다).
    var callEnabled: Bool = true

    static func == (lhs: Character, rhs: Character) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    /// 화면을 열기 전 자리만 채워 두는 빈 값.
    ///
    /// 예전에는 여기에 목데이터 캐릭터를 박아 뒀다. 실제 캐릭터를 넣기 전에 화면이 한 번
    /// 그려지면 그 가짜 캐릭터의 이름과 사진이 잠깐 보였다 — 통화를 걸었는데 엉뚱한
    /// 사람이 뜨던 게 그것이다. 빈 값이면 아무것도 안 보인다.
    static let placeholder = Character(
        id: "", name: "", handle: "", desc: "",
        followers: "", posts: 0, online: false, hue: 0
    )
}

struct ChatMessage: Identifiable {
    let id: Int
    let fromMe: Bool
    let text: String
    var kind: Kind = .normal
    /// kind == .photo 일 때만 채워진다.
    var photo: ChatPhoto? = nil

    enum Kind {
        case normal   // 일반 텍스트 채팅
        case divider  // "———— 23:45 통화 종료 ————" 같은 구분선
        case call     // 영상통화 중 나눈 메시지 (식별 표시)
        case photo    // 캐릭터가 보낸 사진
    }
}

struct ChatRow: Identifiable {
    let id: Int
    let characterName: String
    let preview: String
    let time: String
    let urgent: Bool
}

struct FollowingRow: Identifiable {
    let id: Int
    let characterName: String
    let desc: String
}

struct CreditPackage: Identifiable {
    let id: Int
    let credits: Int
    let price: String
    let badge: String?
}

struct SettingsMenuItem: Identifiable {
    let id: Int
    let title: String
    let subtitle: String?
    let icon: String
    let destructive: Bool
}

struct SubscriptionPlan: Identifiable {
    let id: String
    let name: String
    let priceLabel: String
    let periodLabel: String?
    let tagline: String
    let dailyCredits: Int
    let badge: String?
    let highlight: Bool
    let hue: Double
    let features: [String]
}

struct SettingsFollowingUser: Identifiable {
    let id: String
    let name: String
    let hue: Double
    let online: Bool
}

struct SettingsDetailItem: Identifiable {
    let id: Int
    let title: String
    let subtitle: String?
    let icon: String?
}

struct SettingsDetailSection: Identifiable {
    let id: String
    let title: String
    let items: [SettingsDetailItem]
}

struct ShortItem: Identifiable {
    let id: Int
    let characterName: String
    let handle: String
    let caption: String
    let sound: String
    let likes: Int
    let comments: Int
    let hue: Double
    /// 앱 번들에 들어 있는 목업 영상 이름. 서버에서 온 항목은 nil 이다.
    let videoName: String?
    /// 서버가 내려준 재생 URL. 이게 있으면 번들 영상 대신 이걸 튼다.
    var videoURL: URL? = nil
    /// 서버가 만들어 둔 썸네일. 있으면 그림 한 장만 받아 그린다.
    var thumbnailURL: URL? = nil
    /// 화질 변형 {이름: URL}. 회선에 따라 골라 쓴다.
    var variants: [String: URL] = [:]
    /// 프로필·통화로 넘어갈 때 쓸 실제 캐릭터 id. 목업 항목은 nil 이다.
    var characterID: Int? = nil
    /// 하단 작성자 아바타에 쓸 실제 프로필 사진. 목업 항목은 nil 이다.
    var photoURL: URL? = nil
    /// 올린 시각. 프로필에서 게시글과 한 줄로 섞어 세우는 데 쓴다.
    var createdAt: Date? = nil
    /// 영상이 아니라 사진인지. 사진 게시글도 쇼츠로 나오는데, 그걸 영상 재생기에
    /// 넣으면 검은 화면만 뜬다. 이 값이 참이면 화면이 그림 한 장을 그린다.
    var isPhoto: Bool = false
    var isLiked: Bool = false
    /// 원본 가로/세로 비. 목록을 원본 비율대로 놓는 데 쓴다.
    /// 서버가 크기를 모르면 nil 이고, 그때는 화면이 세로 기본값으로 자리를 잡는다.
    var aspectRatio: Double? = nil
    /// 아직 안 산 유료 편이면 그 상품. 있으면 화면이 재생 대신 잠금 막과 구매를 그린다.
    var paidOffer: PaidOffer? = nil

    init(
        id: Int,
        characterName: String,
        handle: String,
        caption: String,
        sound: String,
        likes: Int,
        comments: Int,
        hue: Double,
        videoName: String?,
        videoURL: URL? = nil,
        thumbnailURL: URL? = nil,
        variants: [String: URL] = [:],
        characterID: Int? = nil,
        photoURL: URL? = nil,
        createdAt: Date? = nil,
        isPhoto: Bool = false,
        aspectRatio: Double? = nil,
        isLiked: Bool = false
    ) {
        self.id = id
        self.characterName = characterName
        self.handle = handle
        self.caption = caption
        self.sound = sound
        self.likes = likes
        self.comments = comments
        self.hue = hue
        self.videoName = videoName
        self.videoURL = videoURL
        self.thumbnailURL = thumbnailURL
        self.variants = variants
        self.characterID = characterID
        self.photoURL = photoURL
        self.createdAt = createdAt
        self.isPhoto = isPhoto
        self.isLiked = isLiked
        self.aspectRatio = aspectRatio
    }

    /// 지금 회선에 맞는 재생 주소.
    ///
    /// 서버가 화질 목록을 내려주면 그중에서 고르고, 없으면 기존 `videoURL` 로 떨어진다.
    /// 한 편이 15초라 재생 도중에는 바꾸지 않는다 — 판단은 다음 영상에서 반영된다.
    @MainActor
    var playbackURL: URL? {
        guard !variants.isEmpty else { return videoURL }
        // 기본은 원본이다. 화질을 깎는 건 회선이 감당 못 할 때뿐이고, 그때도 원본을
        // 버리는 게 아니라 다음 후보로 물러설 뿐이다.
        //
        // hq 는 원본과 눈으로 구분되지 않는 재인코딩본이라 원본이 없을 때만 쓴다.
        switch NetworkQuality.shared.level {
        case .high:
            return variants["original"] ?? variants["hq"] ?? variants["standard"] ?? videoURL
        case .standard:
            return variants["standard"] ?? variants["hq"] ?? variants["original"] ?? videoURL
        }
    }

    /// 프로필·통화로 넘어갈 때 쓸 캐릭터.
    ///
    /// 서버 항목은 characterID 로 만든다. 이름으로 목업을 찾으면 실제 캐릭터(박세라 등)가
    /// 목록에 없어 항상 첫 번째(Vivian)로 떨어져 엉뚱한 프로필이 열린다.
    /// Character.id 는 문자열이지만 화면들이 Int(character.id) 로 백엔드 id 를 꺼내 쓴다.
    var character: Character {
        // characterID 가 없으면 그 항목 자체의 값으로 만든다. 예전에는 목업 목록에서
        // 이름으로 찾았는데, 실제 캐릭터는 그 목록에 없으니 항상 첫 번째 가짜 캐릭터로
        // 떨어졌다 — 엉뚱한 사람의 프로필과 사진이 뜨던 원인 중 하나다.
        guard let characterID else {
            return Character(
                id: "", name: characterName, handle: handle, desc: "",
                followers: "", posts: 0, online: true, hue: hue
            )
        }
        return Character(
            id: String(characterID),
            name: characterName,
            handle: handle,
            desc: "",
            followers: "",
            posts: 0,
            online: true,
            hue: hue
        )
    }

    /// 서버 응답 한 편을 화면이 쓰는 항목으로 옮긴다.
    /// hue 는 영상이 없을 때만 쓰는 배경색이라 서버 항목은 id 로 적당히 흩어 준다.
    init(feed: ShortsFeedItem) {
        self.init(
            id: feed.id,
            characterName: feed.characterName ?? "",
            handle: feed.handle ?? "",
            caption: feed.caption ?? "",
            sound: feed.sound ?? "",
            likes: feed.likeCount,
            comments: feed.commentCount,
            hue: Double(feed.id % 10) / 10,
            videoName: nil,
            videoURL: feed.videoURL.flatMap(URL.init(string:)),
            thumbnailURL: feed.thumbnailURL.flatMap(URL.init(string:)),
            variants: feed.variants.compactMapValues(URL.init(string:)),
            characterID: feed.characterID,
            photoURL: feed.profilePhotoURL.flatMap(URL.init(string:)),
            createdAt: feed.createdAt,
            isPhoto: feed.mediaType == "image",
            aspectRatio: {
                guard let w = feed.width, let h = feed.height, w > 0, h > 0 else { return nil }
                return Double(w) / Double(h)
            }()
        )
        self.isLiked = feed.liked
        self.paidOffer = feed.paidOffer
    }
}

enum AppScreen: Equatable {
    case explore
    case search
    case searchResults(String)
    case shorts
    case settings
    case settingsDetail
    case plans
    case morningCall
    case shortsPlayer(Int)
    case callStagePicker
    case callConnecting
    case profile
    case chat
    case following
    case chatRoom
    case videoCall
}

enum NavTab: String, CaseIterable, Identifiable {
    case explore
    case shorts
    case chat
    case profile

    var id: String { rawValue }

    var title: String {
        switch self {
        case .explore: "탐색"
        case .shorts: "숏츠"
        case .chat: "통화"
        case .profile: "MY"
        }
    }

    var icon: String {
        switch self {
        case .explore: "safari"
        case .shorts: "play.rectangle.fill"
        case .chat: "video.fill"
        case .profile: "person.fill"
        }
    }
}

enum SampleData {
    /// 서버에서만 받는다. 목업 인물을 채워 두면 실제 데이터가 오기 전에 화면에 새어 나온다.
    static let characters: [Character] = []

    /// 서버에서만 받는다. 목업 인물을 채워 두면 실제 데이터가 오기 전에 화면에 새어 나온다.
    static let initialPosts: [Post] = []

    static let initialRecents = ["Vivian", "Iris", "Noir"]

    static let chatRailNames = ["Vivian", "Noir", "Iris", "Rin", "Vivian"]

    static let chatRows: [ChatRow] = [
        ChatRow(id: 0, characterName: "Vivian", preview: "영상통화를 요청했어요", time: "방금", urgent: true),
        ChatRow(id: 1, characterName: "Noir", preview: "저녁 메뉴 뭐야", time: "1시간", urgent: false),
        ChatRow(id: 2, characterName: "Iris", preview: "오늘은 좀 피곤하네", time: "5시간", urgent: false),
        ChatRow(id: 3, characterName: "Rin", preview: "주말에 같이 영화 볼래?", time: "어제", urgent: false),
    ]

    /// 서버에서만 받는다. 목업 인물을 채워 두면 실제 데이터가 오기 전에 화면에 새어 나온다.
    static let followingRows: [FollowingRow] = []

    static let initialChatMessages: [ChatMessage] = [
        ChatMessage(id: 1, fromMe: false, text: "오늘 왜 이렇게 늦게 왔어?"),
        ChatMessage(id: 2, fromMe: true, text: "미안, 지금 왔어."),
        ChatMessage(id: 3, fromMe: false, text: "23:40 통화 시작", kind: .divider),
        ChatMessage(id: 4, fromMe: false, text: "얼굴 보니까 좋다 🥰", kind: .call),
        ChatMessage(id: 5, fromMe: true, text: "나도, 목소리 들으니까 마음이 놓여", kind: .call),
        ChatMessage(id: 6, fromMe: false, text: "23:45 통화 종료", kind: .divider),
        ChatMessage(id: 7, fromMe: false, text: "아까 못다 한 얘기, 이미지로 설명해줄게.", kind: .normal),
    ]

    static let videoMessages = [
        "오늘 하루 어떻어요?",
        "보고 싶었어요 🌙",
        "같이 있으니까 좋다",
    ]

    static let creditBalance = 2_400

    // 내가 좋아요한 캐릭터 (쇼츠 필터용 샘플)
    static let likedCharacterNames: Set<String> = ["Vivian", "Iris"]

    // 가격·크레딧 수치는 서버 app_config(price.*)가 원본이다. 상수로 박아 두지 않는다.
    static var subscriptionPlans: [SubscriptionPlan] {
        let freeDaily = PricingConfig.value("plan_free_daily_credits")
        let previewMinutes = RemoteConfig.int("plan.call_preview_minutes", fallback: 1)
        let freeChatDaily = RemoteConfig.int("plan.free_chat_daily_messages", fallback: 30)
        let freeCharacters = RemoteConfig.int("plan.free_character_count", fallback: 3)
        let lightMinutes = RemoteConfig.int("plan.light_call_minutes_daily", fallback: 10)
        let lightBonus = RemoteConfig.int("plan.light_signup_bonus")
        let premiumBonus = RemoteConfig.int("plan.premium_monthly_bonus")
        let lightDaily = PricingConfig.value("plan_light_daily_credits")
        let premiumDaily = PricingConfig.value("plan_premium_daily_credits")
        return [
        SubscriptionPlan(
            id: "free",
            name: "무료",
            priceLabel: PricingConfig.currencyLabel(0),
            periodLabel: nil,
            tagline: LocaleStore.text("가볍게 시작하기"),
            dailyCredits: freeDaily,
            badge: nil,
            highlight: false,
            hue: 0.0,
            features: [
                LocaleStore.text("출석 크레딧 매일 {n}").replacingOccurrences(of: "{n}", with: "\(freeDaily)"),
                LocaleStore.text("영상통화 미리보기 {n}분").replacingOccurrences(of: "{n}", with: "\(previewMinutes)"),
                LocaleStore.text("채팅 하루 {n}메시지").replacingOccurrences(of: "{n}", with: "\(freeChatDaily)"),
                LocaleStore.text("기본 캐릭터 {n}명").replacingOccurrences(of: "{n}", with: "\(freeCharacters)"),
            ]
        ),
        SubscriptionPlan(
            id: "light",
            name: LocaleStore.text("라이트"),
            priceLabel: PricingConfig.wonLabel("plan_light_monthly"),
            periodLabel: "/월",
            tagline: LocaleStore.text("매일 즐기는"),
            dailyCredits: lightDaily,
            badge: LocaleStore.text("인기"),
            highlight: false,
            hue: 0.55,
            features: [
                LocaleStore.text("출석 크레딧 매일 {n}").replacingOccurrences(of: "{n}", with: "\(lightDaily)"),
                LocaleStore.text("가입 보너스 +{n}").replacingOccurrences(of: "{n}", with: "\(lightBonus.formatted())"),
                LocaleStore.text("영상통화 하루 {n}분").replacingOccurrences(of: "{n}", with: "\(lightMinutes)"),
                LocaleStore.text("채팅 무제한"),
                LocaleStore.text("전체 캐릭터 · HD 화질"),
                LocaleStore.text("광고 제거"),
            ]
        ),
        SubscriptionPlan(
            id: "premium",
            name: LocaleStore.text("프리미엄"),
            priceLabel: PricingConfig.wonLabel("plan_premium_monthly"),
            periodLabel: "/월",
            tagline: LocaleStore.text("제한 없이 전부"),
            dailyCredits: premiumDaily,
            badge: LocaleStore.text("추천"),
            highlight: true,
            hue: 0.78,
            features: [
                LocaleStore.text("출석 크레딧 매일 {n}").replacingOccurrences(of: "{n}", with: "\(premiumDaily)"),
                LocaleStore.text("월 보너스 +{n}").replacingOccurrences(of: "{n}", with: "\(premiumBonus.formatted())"),
                LocaleStore.text("영상통화 무제한 · 우선연결"),
                LocaleStore.text("채팅 무제한"),
                LocaleStore.text("전체 + 독점 캐릭터"),
                LocaleStore.text("HD 화질 + 보이스"),
                LocaleStore.text("광고 제거"),
            ]
        ),
        ]
    }

    static var creditPackages: [CreditPackage] {
        (1...4).map { index in
            CreditPackage(
                id: index - 1,
                credits: PricingConfig.value("credit_package_\(index)_credits"),
                price: PricingConfig.currencyLabel(
                    PricingConfig.value("credit_package_\(index)_won")
                ),
                badge: index == 2 ? "인기" : (index == 4 ? "베스트" : nil)
            )
        }
    }

    static let settingsFollowing: [SettingsFollowingUser] = [
        SettingsFollowingUser(id: "luna", name: "Luna", hue: 0.78, online: true),
        SettingsFollowingUser(id: "sophia", name: "Sophia", hue: 0.55, online: true),
        SettingsFollowingUser(id: "iris", name: "Iris", hue: 0.12, online: true),
        SettingsFollowingUser(id: "rose", name: "Rose", hue: 0.95, online: true),
        SettingsFollowingUser(id: "maya", name: "Maya", hue: 0.35, online: false),
    ]

    /// 눌러서 아무 데도 안 가는 줄은 넣지 않는다 — 심사자가 제일 먼저 누르는 곳이고,
    /// 반응 없는 메뉴는 2.1(동작하지 않는 기능)로 읽힌다.
    /// `무료 크레딧 받기`·`결제 내역`은 화면이 생기면 여기로 되돌린다.
    static var settingsMenuItems: [SettingsMenuItem] {
        var items: [SettingsMenuItem] = []
        if AppConfig.paymentsEnabled {
            items.append(SettingsMenuItem(id: 2, title: "무료 크레딧 받기", subtitle: "출석 체크, 이벤트 참여", icon: "bolt.fill", destructive: false))
        }
        if AppConfig.paymentsEnabled || AppConfig.creditPurchaseEnabled {
            items.append(SettingsMenuItem(id: 0, title: "결제 내역", subtitle: "크레딧 충전 및 사용 내역", icon: "creditcard", destructive: false))
        }
        items.append(SettingsMenuItem(id: 3, title: "고객문의", subtitle: "문의하기 · 자주 묻는 질문", icon: "questionmark.circle", destructive: false))
        return items
    }

    /// 서버에서만 받는다. 목업 인물을 채워 두면 실제 데이터가 오기 전에 화면에 새어 나온다.
    static let shortItems: [ShortItem] = []

    static let settingsDetailSections: [SettingsDetailSection] = [
        SettingsDetailSection(
            id: "account",
            title: "알림 및 계정",
            items: [
                SettingsDetailItem(id: 0, title: "알림 설정", subtitle: "마케팅 수신, 푸시 알림 관리", icon: "bell"),
                SettingsDetailItem(id: 1, title: "계정 설정", subtitle: "프로필 수정, 로그아웃, 회원 탈퇴", icon: "person"),
                SettingsDetailItem(id: 2, title: "개인정보 보호", subtitle: "개인정보처리방침 확인", icon: "gearshape"),
                SettingsDetailItem(id: 3, title: "차단 목록", subtitle: "차단한 캐릭터 관리", icon: "xmark"),
            ]
        ),
        SettingsDetailSection(
            id: "support",
            title: "지원",
            items: [
                SettingsDetailItem(id: 4, title: "공지사항", subtitle: "최신 업데이트 및 이벤트", icon: "star"),
                SettingsDetailItem(id: 5, title: "고객센터", subtitle: "문의 및 지원", icon: "message"),
            ]
        ),
        SettingsDetailSection(
            id: "appInfo",
            title: "앱 정보",
            items: [
                SettingsDetailItem(id: 7, title: "앱 정보", subtitle: nil, icon: nil),
                SettingsDetailItem(id: 8, title: "약관 및 정책", subtitle: nil, icon: nil),
            ]
        ),
    ]

    static func character(named name: String) -> Character {
        // 못 찾으면 빈 값. 예전에는 characters[0] 로 떨어져 남의 사진이 붙었다.
        characters.first { $0.name == name } ?? .placeholder
    }
}

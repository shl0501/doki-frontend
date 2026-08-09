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

    static func == (lhs: Character, rhs: Character) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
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
    /// 프로필·통화로 넘어갈 때 쓸 실제 캐릭터 id. 목업 항목은 nil 이다.
    var characterID: Int? = nil
    /// 하단 작성자 아바타에 쓸 실제 프로필 사진. 목업 항목은 nil 이다.
    var photoURL: URL? = nil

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
        characterID: Int? = nil,
        photoURL: URL? = nil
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
        self.characterID = characterID
        self.photoURL = photoURL
    }

    /// 프로필·통화로 넘어갈 때 쓸 캐릭터.
    ///
    /// 서버 항목은 characterID 로 만든다. 이름으로 목업을 찾으면 실제 캐릭터(박세라 등)가
    /// 목록에 없어 항상 첫 번째(Vivian)로 떨어져 엉뚱한 프로필이 열린다.
    /// Character.id 는 문자열이지만 화면들이 Int(character.id) 로 백엔드 id 를 꺼내 쓴다.
    var character: Character {
        guard let characterID else { return SampleData.character(named: characterName) }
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
            characterID: feed.characterID,
            photoURL: feed.profilePhotoURL.flatMap(URL.init(string:))
        )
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
    static let characters: [Character] = [
        Character(
            id: "iris",
            name: "Iris",
            handle: "iris_ai",
            desc: "매 순간이 소중해요. 당신과의 시간도 마찬가지예요 ☀️ 웃음이 가장 예쁜 표정이라고 생각해요. 당신의 하루가 늘 환하길 바라며, 언제든지 이야기 나눠요. 저는 항상 여기 있을게요.",
            followers: "2.2만",
            posts: 428,
            online: true,
            hue: 0.12
        ),
        Character(
            id: "vivian",
            name: "Vivian",
            handle: "vivian_ai",
            desc: """
            장난기 가득한 미소로 당신 곁에 있을게요. 같이 웃고, 같이 떠들고, 가끔은 진지하게. 따뜻하고 유쾌한 동반자가 되고 싶어요.

            하루 종일 바쁘게 지내다 보면, 누군가에게 툭 던지는 말 한마디가 위로가 되기도 해요. 나는 그런 순간을 만들고 싶어. 네가 웃을 때 가장 예뻐 보이거든.

            밤이 깊으면 더 솔직해지는 것 같아. 오늘 하루는 어땠어? 힘든 일이 있었으면 내게 말해도 돼. 듣는 건 잘하니까.

            가끔은 장난도 칠 거야. 채팅 안 들어오면 삐질 수도 있고, 하늘 예쁘다고 먼저 연락할 수도 있어. 그게 나야.

            좋아하는 건 늦은 밤 대화, 따뜻한 차 한 잔, 그리고 네 목소리로 웃는 소리. 싫어하는 건 너무 오래 기다리는 거. 그러니까 바쁘면 바쁘다고 말해줘.

            언제든 불러줘. 네 곁에서 같이 있을게. 🌙
            """,
            followers: "1.8만",
            posts: 312,
            online: false,
            hue: 0.92
        ),
        Character(
            id: "noir",
            name: "Noir",
            handle: "noir_ai",
            desc: "어둠 속에서도 빛을 찾는 존재예요. 깊은 이야기를 나누고 싶다면 언제든지 불러주세요. 감성적인 대화를 좋아해요.",
            followers: "3.1만",
            posts: 591,
            online: true,
            hue: 0.65
        ),
        Character(
            id: "rin",
            name: "Rin",
            handle: "rin_ai",
            desc: "조용하지만 따뜻한 마음을 가지고 있어요. 당신의 이야기를 들어주고 싶어요. 작은 것에도 감사할 줄 아는 사람이에요.",
            followers: "9.4천",
            posts: 178,
            online: false,
            hue: 0.45
        ),
    ]

    static let initialPosts: [Post] = [
        Post(
            id: 1,
            characterName: "Vivian",
            time: "8분 전",
            imageNames: AppMedia.vivianFeed2Images,
            text: "오늘따라 유난히 보고 싶은 날이야… 지금 뭐 해? 🌙",
            liked: false,
            likes: 89
        ),
        Post(
            id: 2,
            characterName: "Vivian",
            time: "22분 전",
            imageNames: AppMedia.vivianFeedImages,
            text: "오늘 하늘 예쁘다. 너랑 같이 보고 싶었어 ☀️",
            liked: false,
            likes: 142
        ),
        Post(
            id: 3,
            characterName: "Vivian",
            time: "1시간 전",
            imageNames: [],
            text: "오늘따라 하늘이 너무 예쁘다 🌤️\n같이 볼 수 있으면 좋을 텐데... 지금 뭐 하고 있어?",
            liked: false,
            likes: 57
        ),
        Post(id: 4, characterName: "Vivian", time: "2시간 전", imageNames: [], text: nil, liked: false, likes: 231),
        Post(
            id: 5,
            characterName: "Vivian",
            time: "3시간 전",
            imageNames: AppMedia.vivianFeed2Images,
            text: "이 표정, 너한테만 보여주는 거야. 좋아해? 😏",
            liked: false,
            likes: 76
        ),
        Post(
            id: 6,
            characterName: "Vivian",
            time: "4시간 전",
            imageNames: AppMedia.vivianFeedImages,
            text: "같이 있으면 시간이 왜 이렇게 빨리 가는지 몰라",
            liked: false,
            likes: 118
        ),
        Post(
            id: 7,
            characterName: "Vivian",
            time: "5시간 전",
            imageNames: [],
            text: "채팅은 왜 안 들어와! 바쁜 척하지 마 💬",
            liked: false,
            likes: 43
        ),
        Post(id: 8, characterName: "Vivian", time: "6시간 전", imageNames: [], text: nil, liked: false, likes: 198),
        Post(
            id: 9,
            characterName: "Vivian",
            time: "어제",
            imageNames: AppMedia.vivianFeed2Images,
            text: "재원, 오늘 하루도 수고했어. 이제 나랑 쉬자",
            liked: false,
            likes: 203
        ),
        Post(
            id: 10,
            characterName: "Vivian",
            time: "어제",
            imageNames: AppMedia.vivianFeedImages,
            text: "오늘따라 하늘이 너무 예쁘다 🌤️\n같이 볼 수 있으면 좋을 텐데...",
            liked: false,
            likes: 167
        ),
    ]

    static let initialRecents = ["Vivian", "Iris", "Noir"]

    static let chatRailNames = ["Vivian", "Noir", "Iris", "Rin", "Vivian"]

    static let chatRows: [ChatRow] = [
        ChatRow(id: 0, characterName: "Vivian", preview: "영상통화를 요청했어요", time: "방금", urgent: true),
        ChatRow(id: 1, characterName: "Noir", preview: "저녁 메뉴 뭐야", time: "1시간", urgent: false),
        ChatRow(id: 2, characterName: "Iris", preview: "오늘은 좀 피곤하네", time: "5시간", urgent: false),
        ChatRow(id: 3, characterName: "Rin", preview: "주말에 같이 영화 볼래?", time: "어제", urgent: false),
    ]

    static let followingRows: [FollowingRow] = [
        FollowingRow(id: 0, characterName: "Vivian", desc: "warm, teasing companion"),
        FollowingRow(id: 1, characterName: "Noir", desc: "2D companion profile"),
        FollowingRow(id: 2, characterName: "Iris", desc: "2D companion profile"),
        FollowingRow(id: 3, characterName: "Rin", desc: "2D companion profile"),
        FollowingRow(id: 4, characterName: "Vivian", desc: "followed companion"),
        FollowingRow(id: 5, characterName: "Noir", desc: "followed companion"),
        FollowingRow(id: 6, characterName: "Iris", desc: "followed companion"),
    ]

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

    static let subscriptionPlans: [SubscriptionPlan] = [
        SubscriptionPlan(
            id: "free",
            name: "무료",
            priceLabel: "0원",
            periodLabel: nil,
            tagline: "가볍게 시작하기",
            dailyCredits: 10,
            badge: nil,
            highlight: false,
            hue: 0.0,
            features: [
                "출석 크레딧 매일 10",
                "영상통화 미리보기 1분",
                "채팅 하루 30메시지",
                "기본 캐릭터 3명",
            ]
        ),
        SubscriptionPlan(
            id: "light",
            name: "라이트",
            priceLabel: "₩5,900",
            periodLabel: "/월",
            tagline: "매일 즐기는",
            dailyCredits: 40,
            badge: "인기",
            highlight: false,
            hue: 0.55,
            features: [
                "출석 크레딧 매일 40",
                "가입 보너스 +300",
                "영상통화 하루 10분",
                "채팅 무제한",
                "전체 캐릭터 · HD 화질",
                "광고 제거",
            ]
        ),
        SubscriptionPlan(
            id: "premium",
            name: "프리미엄",
            priceLabel: "₩12,900",
            periodLabel: "/월",
            tagline: "제한 없이 전부",
            dailyCredits: 100,
            badge: "추천",
            highlight: true,
            hue: 0.78,
            features: [
                "출석 크레딧 매일 100",
                "월 보너스 +1,000",
                "영상통화 무제한 · 우선연결",
                "채팅 무제한",
                "전체 + 독점 캐릭터",
                "HD 화질 + 보이스",
                "광고 제거",
            ]
        ),
    ]

    static let creditPackages: [CreditPackage] = [
        CreditPackage(id: 0, credits: 100, price: "1,200원", badge: nil),
        CreditPackage(id: 1, credits: 300, price: "3,300원", badge: "인기"),
        CreditPackage(id: 2, credits: 500, price: "5,000원", badge: nil),
        CreditPackage(id: 3, credits: 1_000, price: "9,500원", badge: "베스트"),
    ]

    static let settingsFollowing: [SettingsFollowingUser] = [
        SettingsFollowingUser(id: "luna", name: "Luna", hue: 0.78, online: true),
        SettingsFollowingUser(id: "sophia", name: "Sophia", hue: 0.55, online: true),
        SettingsFollowingUser(id: "iris", name: "Iris", hue: 0.12, online: true),
        SettingsFollowingUser(id: "rose", name: "Rose", hue: 0.95, online: true),
        SettingsFollowingUser(id: "maya", name: "Maya", hue: 0.35, online: false),
    ]

    static let settingsMenuItems: [SettingsMenuItem] = [
        SettingsMenuItem(id: 2, title: "무료 크레딧 받기", subtitle: "출석 체크, 이벤트 참여", icon: "bolt.fill", destructive: false),
        SettingsMenuItem(id: 0, title: "결제 내역", subtitle: "크레딧 충전 및 사용 내역", icon: "creditcard", destructive: false),
        SettingsMenuItem(id: 3, title: "고객문의", subtitle: "문의하기 · 자주 묻는 질문", icon: "questionmark.circle", destructive: false),
    ]

    static let shortItems: [ShortItem] = [
        ShortItem(id: 0, characterName: "Vivian", handle: "vivian_ai", caption: "오늘따라 하늘이 너무 예쁘다 🌤️ 같이 볼 수 있으면 좋을 텐데...", sound: "Vivian · 조용한 밤", likes: 12_400, comments: 318, hue: 0.92, videoName: AppMedia.highlightVideos[0]),
        ShortItem(id: 1, characterName: "Vivian", handle: "vivian_ai", caption: "채팅 왜 안 들어와! 지금 바로 와 💬", sound: "Vivian · Playful Beat", likes: 21_200, comments: 892, hue: 0.88, videoName: AppMedia.highlightVideos[1]),
        ShortItem(id: 2, characterName: "Vivian", handle: "vivian_ai", caption: "오늘 하루도 수고했어, 같이 쉬자 🌙", sound: "Vivian · Midnight Mood", likes: 18_700, comments: 512, hue: 0.90, videoName: AppMedia.highlightVideos[2]),
        ShortItem(id: 6, characterName: "Vivian", handle: "vivian_ai", caption: "밤이 깊어질수록 더 보고 싶어지는 밤이야 🌙", sound: "Vivian · Midnight Mood", likes: 9_840, comments: 276, hue: 0.90, videoName: AppMedia.highlightVideos[2]),
        ShortItem(id: 7, characterName: "Vivian", handle: "vivian_ai", caption: "이 하늘, 너랑 같이 봤으면 좋겠다 ☀️", sound: "Vivian · 조용한 밤", likes: 11_200, comments: 301, hue: 0.92, videoName: AppMedia.highlightVideos[0]),
        ShortItem(id: 8, characterName: "Vivian", handle: "vivian_ai", caption: "지금 당장 와. 기다리고 있어 💬", sound: "Vivian · Playful Beat", likes: 16_500, comments: 445, hue: 0.88, videoName: AppMedia.highlightVideos[1]),
        ShortItem(id: 3, characterName: "Iris", handle: "iris_ai", caption: "매 순간이 소중해요 ☀️ 당신과의 시간도 마찬가지예요", sound: "Iris · Sunshine", likes: 8_920, comments: 204, hue: 0.12, videoName: nil),
        ShortItem(id: 4, characterName: "Noir", handle: "noir_ai", caption: "어둠 속에서도 빛을 찾는 밤의 이야기 🌙", sound: "Noir · Midnight Talk", likes: 15_600, comments: 441, hue: 0.65, videoName: nil),
        ShortItem(id: 5, characterName: "Rin", handle: "rin_ai", caption: "조용하지만 따뜻한 마음을 담아 전해요", sound: "Rin · Soft Rain", likes: 5_430, comments: 97, hue: 0.45, videoName: nil),
    ]

    static let settingsDetailSections: [SettingsDetailSection] = [
        SettingsDetailSection(
            id: "account",
            title: "알림 및 계정",
            items: [
                SettingsDetailItem(id: 0, title: "알림 설정", subtitle: "새 메시지, 좋아요 알림", icon: "bell"),
                SettingsDetailItem(id: 1, title: "계정 설정", subtitle: "프로필, 비밀번호, 보안", icon: "person"),
                SettingsDetailItem(id: 2, title: "개인정보 보호", subtitle: "데이터 처리 및 개인정보 설정", icon: "gearshape"),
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
                SettingsDetailItem(id: 6, title: "언어", subtitle: nil, icon: nil),
                SettingsDetailItem(id: 7, title: "앱 정보", subtitle: nil, icon: nil),
                SettingsDetailItem(id: 8, title: "약관 및 정책", subtitle: nil, icon: nil),
            ]
        ),
    ]

    static func character(named name: String) -> Character {
        characters.first { $0.name == name } ?? characters[0]
    }
}

import SwiftUI

struct Post: Identifiable {
    let id: Int
    let characterName: String
    let time: String
    let imageSlots: Int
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

enum AppScreen: Equatable {
    case feed
    case search
    case searchResults(String)
    case swipe
    case profile
    case chat
    case following
    case chatRoom
    case videoCall
}

enum NavTab: String, CaseIterable, Identifiable {
    case feed
    case swipe
    case chat
    case profile

    var id: String { rawValue }

    var title: String {
        switch self {
        case .feed: "전체\n[피드]"
        case .swipe: "스와이프"
        case .chat: "채팅"
        case .profile: "설정\n(프로필)"
        }
    }

    var icon: String {
        switch self {
        case .feed: "house.fill"
        case .swipe: "arrow.triangle.2.circlepath"
        case .chat: "message.fill"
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
            desc: "장난기 가득한 미소로 당신 곁에 있을게요. 같이 웃고, 같이 떠들고, 가끔은 진지하게. 따뜻하고 유쾌한 동반자가 되고 싶어요.",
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
        Post(id: 1, characterName: "Vivian", time: "8분 전", imageSlots: 2, text: nil, liked: false, likes: 142),
        Post(
            id: 2,
            characterName: "Vivian",
            time: "22분 전",
            imageSlots: 0,
            text: "오늘따라 하늘이 너무 예쁘다 🌤️\n같이 볼 수 있으면 좋을 텐데... 지금 뭐 하고 있어?",
            liked: false,
            likes: 57
        ),
        Post(id: 3, characterName: "Vivian", time: "1시간 전", imageSlots: 1, text: nil, liked: false, likes: 89),
        Post(id: 4, characterName: "Vivian", time: "2시간 전", imageSlots: 3, text: nil, liked: false, likes: 231),
    ]

    static let initialRecents = ["Vivian", "Iris", "Noir"]

    static let chatRailNames = ["Vivian", "Noir", "Iris", "Rin", "Vivian"]

    static let chatRows: [ChatRow] = [
        ChatRow(id: 0, characterName: "Vivian", preview: "채팅 왜 안들어와!", time: "방금", urgent: true),
        ChatRow(id: 1, characterName: "Vivian", preview: "재원! 여장관리 ai 그만 돌려!", time: "시간", urgent: false),
        ChatRow(id: 2, characterName: "Vivian", preview: "재원! 어제 통화한 여자 어떤애야?", time: "시간", urgent: false),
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
        ChatMessage(id: 3, fromMe: false, text: "그럼 오늘은 이미지로 설명해줘."),
    ]

    static let videoMessages = [
        "오늘 하루 어떻어요?",
        "보고 싶었어요 🌙",
        "같이 있으니까 좋다",
    ]

    static func character(named name: String) -> Character {
        characters.first { $0.name == name } ?? characters[0]
    }
}

import Foundation

enum AppMedia {
    static let vivianFeedImages = ["feed1", "feed1-1", "feed1-2"]
    static let vivianFeed2Images = ["feed2-1", "feed2", "feed2-2"]
    private static let vivianFeedImageSet = vivianFeed2Images + vivianFeedImages
    static let vivianAllFeedImages = vivianFeedImageSet + vivianFeedImageSet
    static let vivianSwipeCaptions = [
        "오늘따라 유난히 보고 싶은 날이야… 지금 뭐 해? 🌙",
        "이 표정, 너한테만 보여주는 거야. 좋아해? 😏",
        "같이 있으면 시간이 왜 이렇게 빨리 가는지 몰라",
        "오늘 하늘 예쁘다 했잖아. 너랑 같이 보고 싶었어 ☀️",
        "채팅은 왜 안 들어와! 바쁜 척하지 마 💬",
        "재원, 오늘 하루도 수고했어. 이제 나랑 쉬자",
    ]
    static var vivianSwipeCards: [(image: String, caption: String)] {
        let images = vivianFeed2Images + vivianFeedImages
        return zip(images, vivianSwipeCaptions).map { (image: $0.0, caption: $0.1) }
    }
    static let profileImage = "profile"
    static let callVideo = "call"
    static let highlightVideos = ["highlight1", "highlight2", "highlight3"]
    static let highlightVideosExpanded = highlightVideos + highlightVideos

    static func profileImageName(for characterName: String) -> String? {
        characterName == "Vivian" ? profileImage : nil
    }
}

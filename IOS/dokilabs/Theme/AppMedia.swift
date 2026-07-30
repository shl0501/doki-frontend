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

    /// 통화 결과 영상. 파일은 dokilabs/Resources/ 에 둔다.
    static let callResultSuccess = "result_success"
    static let callResultFail = "result_fail"

    /// 로그인 화면 배경 영상(이서연 프로필 영상).
    /// 로그인 전에는 토큰이 없어 서버에서 못 받아오니 번들에 둔다. 배경이라 소리는 뺐다.
    static let loginBackgroundVideo = "login_bg"

    /// 다음에 틀 결과. 아직 판정 로직이 없어 성공/실패를 번갈아 낸다.
    /// 통화를 넘겨도 이어지도록 순번을 저장한다.
    static func nextCallResultIsSuccess() -> Bool {
        let key = "dokilabs.callResultIndex"
        let index = UserDefaults.standard.integer(forKey: key)
        UserDefaults.standard.set(index + 1, forKey: key)
        return index % 2 == 0
    }
    static let highlightVideos = ["highlight1", "highlight2", "highlight3"]
    static let highlightVideosExpanded = highlightVideos + highlightVideos

    static func profileImageName(for characterName: String) -> String? {
        characterName == "Vivian" ? profileImage : nil
    }
}

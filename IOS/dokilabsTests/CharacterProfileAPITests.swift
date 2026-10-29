import XCTest
@testable import dokilabs

final class CharacterProfileAPITests: XCTestCase {
    func testRequestBypassesLocalCacheAndCarriesAuthentication() throws {
        let baseURL = try XCTUnwrap(URL(string: "http://127.0.0.1:8000"))

        let request = CharacterProfileAPI.makeRequest(
            baseURL: baseURL,
            characterID: 7,
            accessToken: "access-token",
            locale: "hi-IN"
        )

        XCTAssertEqual(request.url?.absoluteString, "http://127.0.0.1:8000/api/v1/characters/7?locale=hi")
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.cachePolicy, .reloadIgnoringLocalCacheData)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Cache-Control"), "no-cache")
        XCTAssertEqual(
            request.value(forHTTPHeaderField: "Authorization"),
            "Bearer access-token"
        )
    }
    func testShortFeedPreservesSavedLikeAndUsesVideoInsteadOfThumbnail() throws {
        let json = #"{"id":42,"character_id":2,"liked":true,"media_type":"video","video_url":"https://example.invalid/clip.mp4","thumbnail_url":"https://example.invalid/thumb.jpg"}"#.data(using: .utf8)!
        let feed = try JSONDecoder().decode(ShortsFeedItem.self, from: json)
        let item = ShortItem(feed: feed)
        XCTAssertTrue(item.isLiked)
        XCTAssertFalse(item.isPhoto)
        XCTAssertEqual(item.videoURL?.pathExtension, "mp4")
        XCTAssertNotEqual(item.videoURL, item.thumbnailURL)
    }

    @MainActor
    func testShortStoreKeepsLikeAcrossPlayerReentryWithoutChangingOtherItems() throws {
        let json = #"[{"id":1,"liked":false},{"id":2,"liked":true}]"#.data(using: .utf8)!
        let rows = try JSONDecoder().decode([ShortsFeedItem].self, from: json)
        let store = ShortsStore()
        store.seed(rows.map(ShortItem.init(feed:)))
        store.setLiked(1, liked: true)
        XCTAssertEqual(store.items.filter(\.isLiked).map(\.id), [1, 2])
        store.setLiked(2, liked: false)
        XCTAssertEqual(store.items.filter(\.isLiked).map(\.id), [1])
    }
}

extension CharacterProfileAPITests {
    func testInteractiveIntroDecodingAndChoiceGate() throws {
        let data = #"[{"no":1,"type":"MONOLOGUE","text":"legacy","presentation":{"title":"Cover","subtitle":"Setup","relationship":"strangers","place":"hospital","time":"night","prologue_panel_nos":[1]}},{"no":2,"type":"CHOICE","text":"pick","choices":[{"id":"a","text":"first","response":"reply","response_type":"MONOLOGUE"},{"id":"b","text":"second","response":"another","response_type":"MESSAGE"}]},{"no":3,"type":"ARRIVAL","text":"here","label":"hospital","action_text":"say hello"}]"#.data(using: .utf8)!
        let panels = try JSONDecoder().decode([StageIntroPanel].self, from: data)
        XCTAssertEqual(panels[0].presentation?.title, "Cover")
        XCTAssertEqual(StageIntroFlow.prologue(panels).map(\.no), [1])
        XCTAssertEqual(StageIntroFlow.feed(panels).map(\.no), [2,3])
        XCTAssertNil(panels[0].choices)
        XCTAssertNil(panels[0].actionText)
        XCTAssertEqual(panels[1].choices?.first?.responseType, "MONOLOGUE")
        XCTAssertEqual(panels[2].label, "hospital")
        XCTAssertEqual(panels[2].actionText, "say hello")
        XCTAssertEqual(StageIntroFlow.available(panels, selected: [:]).map(\.no), [1,2])
        XCTAssertEqual(StageIntroFlow.available(panels, selected: [2:"invalid"]).map(\.no), [1,2])
        XCTAssertEqual(StageIntroFlow.available(panels, selected: [2:"b"]).map(\.no), [1,2,3])
    }
    func testIntroSkipsUnknownAndMalformedPanelsWithoutBlockingLegacy() throws {
        let data = #"[{"no":3,"type":"TRANSITION","text":"go"},{"no":2,"type":"CHOICE","text":"broken"},{"no":1,"type":"MONOLOGUE","text":"old"},{"no":4,"type":"FUTURE","text":"unknown"}]"#.data(using: .utf8)!
        let panels = try JSONDecoder().decode([StageIntroPanel].self, from: data)
        XCTAssertEqual(StageIntroFlow.available(panels, selected: [:]).map(\.no), [1,3])
    }
}

extension CharacterProfileAPITests {
    func testProfileCardFieldsDefaultWhenServerOmitsThem() throws {
        let data = #"{"id":7,"name":"채린","job":"대학생","tmi":" 비 오는 날을 좋아한다 "}"#.data(using: .utf8)!
        let detail = try JSONDecoder().decode(CharacterProfileDetail.self, from: data)
        XCTAssertNil(detail.mbti)
        XCTAssertNil(detail.favoriteFoods)
        XCTAssertNil(detail.favoriteDrink)
        XCTAssertNil(detail.dislikes)
        XCTAssertNil(detail.idealDate)
        XCTAssertNil(detail.everydayHabit)
        XCTAssertNil(detail.contentLocale)
        // 목록이 없으면 nil 이다 — 빈 목록(어느 언어로도 못 건다)과 구별해야 한다.
        XCTAssertNil(detail.callLocales)
        XCTAssertEqual(detail.tmiItems, [])
        // 예전 `tmi` 한 줄이 열린 줄 하나로 떨어진다.
        XCTAssertEqual(
            detail.tmiRows,
            [CharacterTMIItem(text: "비 오는 날을 좋아한다", revealStage: 0, locked: false)]
        )

        let bare = try JSONDecoder().decode(CharacterProfileDetail.self, from: #"{"id":8}"#.data(using: .utf8)!)
        XCTAssertEqual(bare.tmiRows, [])
    }

    func testProfileCardFieldsDecodeIncludingLockedTMI() throws {
        let data = #"{"id":7,"mbti":"ENFJ","favorite_foods":"학교 앞 떡볶이, 청포도 젤리, 계란 샌드위치","favorite_drink":"아이스 바닐라 라떼","dislikes":"오이, 약속 어기기","ideal_date":"한강 산책","everyday_habit":"자기 전 일기 쓰기","tmi":"legacy","tmi_items":[{"text":"왼손잡이다","reveal_stage":1,"locked":false},{"text":null,"reveal_stage":2,"locked":true},{"reveal_stage":3,"locked":true}],"content_locale":"ko","call_locales":["ko","en"]}"#.data(using: .utf8)!
        let detail = try JSONDecoder().decode(CharacterProfileDetail.self, from: data)
        XCTAssertEqual(detail.mbti, "ENFJ")
        XCTAssertEqual(detail.favoriteFoods, "학교 앞 떡볶이, 청포도 젤리, 계란 샌드위치")
        XCTAssertEqual(detail.favoriteDrink, "아이스 바닐라 라떼")
        XCTAssertEqual(detail.dislikes, "오이, 약속 어기기")
        XCTAssertEqual(detail.idealDate, "한강 산책")
        XCTAssertEqual(detail.everydayHabit, "자기 전 일기 쓰기")
        XCTAssertEqual(detail.contentLocale, "ko")
        XCTAssertEqual(detail.callLocales, ["ko", "en"])
        XCTAssertEqual(detail.tmiItems.count, 3)
        XCTAssertEqual(detail.tmiItems[0], CharacterTMIItem(text: "왼손잡이다", revealStage: 1, locked: false))
        XCTAssertNil(detail.tmiItems[1].text)
        XCTAssertTrue(detail.tmiItems[1].locked)
        XCTAssertEqual(detail.tmiItems[1].revealStage, 2)
        XCTAssertEqual(detail.tmiItems[2].revealStage, 3)
        // `tmi_items` 가 있으면 예전 `tmi` 는 쓰지 않는다.
        XCTAssertEqual(detail.tmiRows, detail.tmiItems)
    }
}

extension CharacterProfileAPITests {
    func testPhotoChatPresentationFieldsDecodeAndStayOptional() throws {
        let data = #"[{"no":1,"type":"MONOLOGUE","text":"a","presentation":{"title":"T","subtitle":"S","relationship":"R","place":"P","time":"오후 2:10","prologue_panel_nos":[1],"layout":"photo_chat","ending_line":"hi","timing":{"typing_ms":100,"future_ms":5},"future_key":true}},{"no":2,"type":"MONOLOGUE","text":"b","presentation":{"title":"T","subtitle":"S","relationship":"R","place":"P","time":"t","prologue_panel_nos":[],"timing":"broken"}}]"#.data(using: .utf8)!
        let panels = try JSONDecoder().decode([StageIntroPanel].self, from: data)
        XCTAssertEqual(panels[0].presentation?.layout, "photo_chat")
        XCTAssertEqual(panels[0].presentation?.endingLine, "hi")
        let timing = PhotoChatTiming(panels[0].presentation?.timing)
        XCTAssertEqual(timing.typing, 100)
        XCTAssertEqual(timing.messageGap, 900)
        XCTAssertNil(panels[1].presentation?.layout)
        XCTAssertNil(panels[1].presentation?.timing)
    }
}

extension CharacterProfileAPITests {
    func testLockedChatPhotoWithoutURLIsHidden() throws {
        let data = #"[{"message_id":1,"photo_id":1,"url":null,"locked":true,"unlock_cost":30},{"message_id":2,"photo_id":2,"url":"https://x.test/a.png","locked":true},{"message_id":3,"photo_id":3,"url":null,"locked":false}]"#.data(using: .utf8)!
        let photos = try JSONDecoder().decode([ChatPhoto].self, from: data)
        XCTAssertEqual(photos.map(\.isHiddenLocked), [true, false, false])
    }
}

extension CharacterProfileAPITests {
    /// 통화 첫 프레임 전 포스터는 그 단계 사진만 쓴다 — 프로필 사진으로 떨어지면 다른 단계가 번쩍인다.
    func testStagePhotoURLPicksOnlyTheRequestedStage() throws {
        let data = #"{"id":3,"profile_photo_url":"https://example.invalid/profile.jpg","stages":[{"index":1,"label":"one","kind":"relationship","unlocked":true,"photo_url":"https://example.invalid/s1.jpg"},{"index":2,"label":"two","kind":"relationship","unlocked":true,"photo_url":"https://example.invalid/s2.jpg"},{"index":3,"label":"three","kind":"relationship","unlocked":false}]}"#.data(using: .utf8)!
        let detail = try JSONDecoder().decode(CharacterProfileDetail.self, from: data)

        XCTAssertEqual(detail.stagePhotoURL(stage: 2)?.lastPathComponent, "s2.jpg")
        XCTAssertEqual(detail.stagePhotoURL(stage: 1)?.lastPathComponent, "s1.jpg")
        // 사진 없는 단계·모르는 단계·단계 미정은 nil(검은 화면). 프로필 사진으로 대신하지 않는다.
        XCTAssertNil(detail.stagePhotoURL(stage: 3))
        XCTAssertNil(detail.stagePhotoURL(stage: 9))
        XCTAssertNil(detail.stagePhotoURL(stage: nil))
        // 연결 화면은 인물만 알아보면 되므로 부르는 쪽이 프로필 사진으로 떨어뜨린다.
        XCTAssertEqual(
            (detail.stagePhotoURL(stage: 3) ?? detail.photoURL)?.lastPathComponent, "profile.jpg"
        )
    }

    func testVoiceProcessingStaysOffOnSimulatorAndByDefault() {
        XCTAssertFalse(CallAudioDevice.wantsVoiceProcessing(configEnabled: false, isSimulator: false))
        XCTAssertFalse(CallAudioDevice.wantsVoiceProcessing(configEnabled: true, isSimulator: true))
        XCTAssertTrue(CallAudioDevice.wantsVoiceProcessing(configEnabled: true, isSimulator: false))
        XCTAssertEqual(CallAudioDevice.voiceProcessingConfigKey, "call.voice_processing_enabled")
    }
}

extension CharacterProfileAPITests {
    /// 2026-10-18 조정: 글자 속도 기본값 45ms 로 통일. 서버 덮어쓰기는 그대로 이긴다.
    func testPhotoChatTimingDefaultsAreFasterAndServerStillWins() {
        let base = PhotoChatTiming()
        XCTAssertEqual(base.char, 45)
        XCTAssertEqual(base.subChar, 45)
        XCTAssertEqual(base.endingChar, 45)
        XCTAssertEqual(base.eraseChar, 0) // 0 = 프롤로그 글을 한 번에 비운다
        let overridden = PhotoChatTiming(["char_ms": 50, "sub_char_ms": 70, "ending_char_ms": 60, "erase_char_ms": 14])
        XCTAssertEqual(overridden.char, 50)
        XCTAssertEqual(overridden.subChar, 70)
        XCTAssertEqual(overridden.endingChar, 60)
        XCTAssertEqual(overridden.eraseChar, 14)
        XCTAssertEqual(PhotoChatTiming(["erase_char_ms": -1]).eraseChar, 0) // 음수는 무시
    }

    /// 13개 키 모두 웹 WEB/src/call/photoChatTiming.ts 와 같은 기본값, 같은 서버 키로 덮인다.
    func testPhotoChatTimingDefaultsAndKeysMatchWeb() {
        let web: [String: Int] = [
            "typing_ms": 600, "message_gap_ms": 900, "char_ms": 45, "sub_char_ms": 45,
            "prologue_hold_ms": 1000, "sub_hold_ms": 900, "photo_loading_ms": 1300, "photo_hold_ms": 900,
            "expand_ms": 750, "crossfade_ms": 1600, "choice_confirm_ms": 320, "erase_char_ms": 0, "ending_char_ms": 45,
        ]
        XCTAssertEqual(PhotoChatTiming(), PhotoChatTiming(web))
        // 키마다 1 을 더해 덮으면 모두 바뀐다 — 키 이름이 하나라도 틀리면 기본값과 같아진다.
        let b = PhotoChatTiming(), t = PhotoChatTiming(web.mapValues { $0 + 1 })
        XCTAssertEqual(
            [t.typing, t.messageGap, t.char, t.subChar, t.prologueHold, t.subHold, t.photoLoading, t.photoHold, t.expand, t.crossfade, t.choiceConfirm, t.eraseChar, t.endingChar],
            [b.typing, b.messageGap, b.char, b.subChar, b.prologueHold, b.subHold, b.photoLoading, b.photoHold, b.expand, b.crossfade, b.choiceConfirm, b.eraseChar, b.endingChar].map { $0 + 1 })
    }

    /// PHOTO 의 선택 칸 `profile`: 없거나·null·모양이 틀려도 패널은 살고 profile 만 nil.
    func testPhotoPanelProfileDecodesAndStaysTolerant() throws {
        let data = #"[{"no":1,"type":"PHOTO","image":"https://x.test/p.png","text":"t","profile":{"name":"인포 지우","status":"상담은 카톡 채널로 편하게 :)"}},{"no":2,"type":"PHOTO","image":"https://x.test/q.png","profile":{"name":"지우","status":null}},{"no":3,"type":"PHOTO","image":"https://x.test/r.png","profile":null},{"no":4,"type":"PHOTO","image":"https://x.test/s.png","profile":{"status":"이름 없음"}},{"no":5,"type":"PHOTO","image":"https://x.test/u.png","profile":"broken"},{"no":6,"type":"PHOTO","image":"https://x.test/v.png"},{"no":7,"type":"MONOLOGUE","text":"m","profile":{"name":"x"}}]"#.data(using: .utf8)!
        let panels = try JSONDecoder().decode([StageIntroPanel].self, from: data)
        XCTAssertEqual(panels.count, 7)
        XCTAssertEqual(panels[0].profile, StageIntroPanelProfile(name: "인포 지우", status: "상담은 카톡 채널로 편하게 :)"))
        XCTAssertEqual(panels[1].profile, StageIntroPanelProfile(name: "지우", status: nil))
        XCTAssertNil(panels[2].profile)
        XCTAssertNil(panels[3].profile)
        XCTAssertNil(panels[4].profile)
        XCTAssertNil(panels[5].profile)
        XCTAssertEqual(panels.map(\.isProfilePhoto), [true, true, false, false, false, false, false])
        XCTAssertEqual(panels[0].imageURL?.absoluteString, "https://x.test/p.png")
    }
}

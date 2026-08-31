import SwiftUI

struct ContentView: View {
    @State private var screen: AppScreen = .explore
    @State private var activeTab: NavTab = .explore
    @State private var searchQuery = ""
    @State private var profileCharacter = Character.placeholder
    @State private var chatRoomCharacter = Character.placeholder
    @State private var previousScreen: AppScreen = .explore
    @State private var followingReturnScreen: AppScreen = .chat
    @State private var chatRoomReturnScreen: AppScreen = .chat
    @State private var videoCallReturnScreen: AppScreen = .chat
    /// 이번 통화를 하기로 한 관계 단계.
    @State private var callStage: CallStage?
    /// 이번 통화의 음성 회선. 연결 화면이 먼저 열고 통화 화면이 이어받는다 —
    /// 첫 마디를 소리로 들으려면 `ttsClientId` 가 그 요청에 실려야 하고,
    /// 그러려면 회선이 요청보다 먼저 서 있어야 한다.
    @State private var callVoice: RtcVoiceSession?
    @State private var callStageReturnScreen: AppScreen = .chat

    private var showsBottomBar: Bool {
        switch screen {
        // 탐색은 바를 단다. 스와이프는 카드를 넘기는 화면이지 몰입해서 보는 화면이
        // 아니라, 여기서 바가 사라지면 다른 탭으로 가는 길이 뒤로가기 하나뿐이 된다.
        case .chatRoom, .videoCall, .following, .profile, .plans, .shortsPlayer,
             .callStagePicker, .callConnecting:
            false
        default:
            true
        }
    }

    /// 탐색은 사진이 화면을 꽉 채워야 하는 화면이라 바가 콘텐츠를 밀지 않는다.
    /// 대신 사진 위에 띄운다 — 바가 탐색에서만 사라지면 다른 탭으로 가는 길이
    /// 끊겨 낯설고, 그렇다고 밀어 올리면 전면 사진이라는 이 화면의 성격을 잃는다.
    private var overlaysBottomBar: Bool { screen == .explore }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                screenContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                if overlaysBottomBar {
                    CustomBottomBar(
                        activeTab: $activeTab,
                        isVisible: showsBottomBar,
                        onSelect: handleNav,
                        floating: true
                    )
                }
            }

            if !overlaysBottomBar {
                CustomBottomBar(
                    activeTab: $activeTab,
                    isVisible: showsBottomBar,
                    onSelect: handleNav
                )
            }
        }
        .background(AppTheme.background)
        // 관계 단계는 화면마다 흩어져 쓰이는데(잠금·뱃지·고백 버튼) 목록을 부르지 않는
        // 화면에서 먼저 열릴 수 있다. 켤 때 한 번 채워 둔다.
        .task { await RelationshipStage.refresh() }
    }

    @ViewBuilder
    private var screenContent: some View {
        switch screen {
        case .explore:
            ExploreView(
                onProfile: openProfile,
                onVideoCall: openVideoCall
            )

        case .search:
            SearchView(
                onBack: { screen = .explore },
                onResults: { query in
                    searchQuery = query
                    screen = .searchResults(query)
                }
            )

        case .searchResults(let query):
            SearchResultsView(
                query: query,
                onBack: { screen = .search }
            )

        case .shorts:
            ShortsView(
                onProfile: openProfile,
                onVideoCall: openVideoCall
            )

        case .settings:
            SettingsView(
                onViewAllFollowing: {
                    followingReturnScreen = .settings
                    screen = .following
                },
                onViewAllShorts: {
                    activeTab = .shorts
                    screen = .shorts
                },
                // 좋아요 목록은 MY 탭 안에서 전체화면으로 훑는다. 여기로는 안 온다.
                onPlayShort: { _ in },
                onOpenCharacter: openProfile,
                onOpenPlans: { screen = .plans },
                onOpenMorningCall: { screen = .morningCall },
                onOpenAppSettings: { screen = .settingsDetail }
            )

        case .settingsDetail:
            SettingsDetailView(onBack: { screen = .settings })

        case .plans:
            PlansView(onBack: { screen = .settings })

        case .morningCall:
            MorningCallView(onBack: { screen = .settings })

        case .shortsPlayer(let startID):
            ShortsPlayerView(
                onProfile: openProfile,
                onVideoCall: openVideoCall,
                onBack: { screen = .settings },
                startItemID: startID
            )

        case .profile:
            ProfileView(
                character: profileCharacter,
                onBack: { screen = previousScreen },
                onChat: { openChat(profileCharacter) },
                onVideoCall: { openVideoCall(profileCharacter) },
                onProfile: openProfile
            )

        case .chat:
            ChatListView(
                onFollowing: {
                    followingReturnScreen = .chat
                    screen = .following
                },
                onRoom: { character in
                    chatRoomCharacter = character
                    chatRoomReturnScreen = .chat
                    screen = .chatRoom
                },
                onVideoCall: openVideoCall,
                onProfile: openProfile
            )

        case .following:
            FollowingListView(onBack: { screen = followingReturnScreen })

        case .chatRoom:
            ChatRoomView(
                character: chatRoomCharacter,
                onBack: { screen = chatRoomReturnScreen },
                onVideoCall: { openVideoCall(chatRoomCharacter) }
            )

        case .callStagePicker:
            CallStagePickerView(
                character: chatRoomCharacter,
                onBack: { screen = callStageReturnScreen },
                onStart: { stage in beginConnecting(chatRoomCharacter, stage: stage) }
            )

        case .callConnecting:
            CallConnectingView(
                character: chatRoomCharacter,
                // 연결 화면은 단계를 고르고 나서만 들어오므로 값이 없을 수 없다.
                stage: callStage ?? CallStage.all(for: chatRoomCharacter.id)[0],
                voice: callVoice,
                onConnected: { screen = .videoCall },
                onCancel: { screen = .callStagePicker }
            )
            .id("connect-\(chatRoomCharacter.id)-\(callStage?.index ?? 0)")

        case .videoCall:
            VideoCallView(
                character: chatRoomCharacter,
                stage: callStage,
                sharedVoice: callVoice,
                onBack: { screen = videoCallReturnScreen },
                // 통화를 끝내고 가는 길이라, 프로필에서 뒤로 가면 통화가 아니라 원래 화면으로 돌아간다.
                onProfile: {
                    profileCharacter = chatRoomCharacter
                    previousScreen = videoCallReturnScreen
                    screen = .profile
                },
                // 방금 깬 단계의 다음으로 바로 이어 건다. 단계 선택 화면을 다시
                // 거치지 않는 건, 결과 화면이 이미 어디로 가는지 말했기 때문이다.
                onNextStage: { stage in beginConnecting(chatRoomCharacter, stage: stage) }
            )
            // 캐릭터나 단계가 바뀌면 통화 화면을 새로 만든다.
            //
            // 이게 없으면 SwiftUI 가 같은 자리의 같은 타입이라고 보고 뷰를 재사용해서
            // @State 가 그대로 남는다. callClips 는 한 번만 불러오도록 되어 있어서
            // (callClips == nil 가드), 2단계로 통화하고 나온 뒤 1단계로 들어가면
            // 이전 단계의 클립이 계속 재생된다.
            .id("call-\(chatRoomCharacter.id)-\(callStage?.index ?? 0)")
        }
    }

    private func openProfile(_ character: Character) {
        profileCharacter = character
        previousScreen = screen
        screen = .profile
    }

    private func openChat(_ character: Character) {
        chatRoomCharacter = character
        chatRoomReturnScreen = screen
        screen = .chatRoom
    }

    /// 통화는 언제나 어느 단계에서 만날지 고르는 것부터 시작한다.
    /// 관계 단계와 무관하게 같은 흐름을 타야 '통화 = 만남'이라는 감각이 일관된다.
    private func openVideoCall(_ character: Character) {
        chatRoomCharacter = character
        callStageReturnScreen = screen

        // 여자친구는 단계를 고르지 않는다.
        //
        // 단계는 원래 '넘어야 할 관문'이라 고르는 행위 자체가 도전 선언이었다.
        // 다 넘고 나면 그 의미가 사라지고 '오늘 어디서 만날까'만 남는데, 그걸 매번
        // 통화 전에 묻는 건 사귀는 사이에 어울리지 않는다. 아무 데서나 만나고,
        // 마음이 바뀌면 통화하다 바꾼다(통화 화면의 갈아입기).
        guard RelationshipStage.isGirlfriend(character.id) else {
            screen = .callStagePicker
            return
        }

        Task {
            guard let cid = Int(character.id),
                  let detail = try? await CharacterProfileAPI.fetch(characterID: cid),
                  let index = LastCallStage.pick(character.id, from: detail.availableStages),
                  let stage = CallStage.all(for: character.id).first(where: { $0.index == index })
            else {
                // 목록을 못 받았으면 고르게 한다 — 아무 단계나 넣고 빈 통화로 들어가는 것보다 낫다.
                screen = .callStagePicker
                return
            }
            beginConnecting(character, stage: stage)
        }
    }

    /// 통화 화면으로 바로 넘기지 않고 연결 화면을 한 번 거친다.
    /// 실제 전화가 잠깐 울리는 그 시간에 첫 영상을 받아 두면 통화가 검은 화면으로 시작하지 않는다.
    private func beginConnecting(_ character: Character, stage: CallStage) {
        chatRoomCharacter = character
        callStage = stage
        // 통화마다 새 회선이다. 지난 통화의 client_id 를 물려 쓰면 서버가 옛 세션으로
        // 소리를 쏜다.
        callVoice = RtcVoiceSession(clientID: "call-\(UUID().uuidString.prefix(8))")
        // 통화를 나오면 단계 선택으로 돌아간다.
        //
        // 전에는 그 앞 화면(탐색·채팅)까지 한 번에 나갔다. 그런데 통화를 마치고
        // 하려는 일은 대개 **같은 캐릭터의 다음 단계**나 방금 판의 재도전이라,
        // 목록까지 밀려나면 그 캐릭터를 다시 찾아 들어와야 했다.
        //
        // 다만 여자친구는 그 화면을 거쳐 오지 않는다. 단계라는 개념 자체가 끝난
        // 사이라, 통화를 나왔더니 고른 적도 없는 단계 목록이 서 있으면 어디서
        // 굴러온 화면인지 알 수 없다. 온 자리로 돌려보낸다.
        videoCallReturnScreen = screen == .callStagePicker ? .callStagePicker : screen
        screen = .callConnecting
    }

    private func startVideoCall(_ character: Character, stage: CallStage?) {
        chatRoomCharacter = character
        callStage = stage
        // 단계를 고르고 왔으면 통화를 끝냈을 때 선택 화면이 아니라 그 앞 화면으로 돌아간다.
        // 단계 선택에서 들어왔으면 거기로 돌아간다. 다른 곳(여자친구 바로 걸기 등)에서
        // 들어왔으면 그 자리로.
        videoCallReturnScreen = screen == .callStagePicker ? .callStagePicker : screen
        screen = .videoCall
    }

    private func handleNav(_ tab: NavTab) {
        switch tab {
        case .explore:
            screen = .explore
        case .shorts:
            screen = .shorts
        case .chat:
            screen = .chat
        case .profile:
            previousScreen = .settings
            screen = .settings
        }
        activeTab = tab
    }
}

#Preview {
    ContentView()
}

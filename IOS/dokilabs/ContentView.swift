import SwiftUI

struct ContentView: View {
    @State private var screen: AppScreen = .explore
    @State private var activeTab: NavTab = .explore
    @State private var searchQuery = ""
    @State private var profileCharacter = SampleData.characters[0]
    @State private var chatRoomCharacter = SampleData.characters[0]
    @State private var previousScreen: AppScreen = .explore
    @State private var followingReturnScreen: AppScreen = .chat
    @State private var chatRoomReturnScreen: AppScreen = .chat
    @State private var videoCallReturnScreen: AppScreen = .chat
    @State private var exploreReturnScreen: AppScreen = .shorts
    @State private var exploreReturnTab: NavTab = .shorts

    private var showsBottomBar: Bool {
        switch screen {
        case .explore, .chatRoom, .videoCall, .following, .profile, .plans, .shortsPlayer:
            false
        default:
            true
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            screenContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            CustomBottomBar(
                activeTab: $activeTab,
                isVisible: showsBottomBar,
                onSelect: handleNav
            )
        }
        .background(AppTheme.background)
    }

    @ViewBuilder
    private var screenContent: some View {
        switch screen {
        case .explore:
            ExploreView(
                onProfile: openProfile,
                onChat: openChat,
                onVideoCall: openVideoCall,
                onBack: {
                    activeTab = exploreReturnTab
                    screen = exploreReturnScreen
                }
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
                onPlayShort: { index in
                    let items = SampleData.shortItems
                    let id = items[index % items.count].id
                    screen = .shortsPlayer(id)
                },
                onOpenPlans: { screen = .plans },
                onOpenAppSettings: { screen = .settingsDetail }
            )

        case .settingsDetail:
            SettingsDetailView(onBack: { screen = .settings })

        case .plans:
            PlansView(onBack: { screen = .settings })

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

        case .videoCall:
            VideoCallView(
                character: chatRoomCharacter,
                onBack: { screen = videoCallReturnScreen },
                // 통화를 끝내고 가는 길이라, 프로필에서 뒤로 가면 통화가 아니라 원래 화면으로 돌아간다.
                onProfile: {
                    profileCharacter = chatRoomCharacter
                    previousScreen = videoCallReturnScreen
                    screen = .profile
                }
            )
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

    private func openVideoCall(_ character: Character) {
        chatRoomCharacter = character
        videoCallReturnScreen = screen
        screen = .videoCall
    }

    private func handleNav(_ tab: NavTab) {
        switch tab {
        case .explore:
            exploreReturnScreen = screen
            exploreReturnTab = activeTab
            screen = .explore
        case .shorts:
            screen = .shorts
        case .chat:
            screen = .chat
        case .profile:
            profileCharacter = SampleData.characters[0]
            previousScreen = .settings
            screen = .settings
        }
        activeTab = tab
    }
}

#Preview {
    ContentView()
}

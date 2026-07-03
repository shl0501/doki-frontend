import SwiftUI

struct ContentView: View {
    @State private var screen: AppScreen = .explore
    @State private var activeTab: NavTab = .explore
    @State private var exploreMode: ExploreView.ExploreMode = .swipe
    @State private var posts = SampleData.initialPosts
    @State private var feedFilter = FeedView.FeedFilter.all
    @State private var searchQuery = ""
    @State private var profileCharacter = SampleData.characters[0]
    @State private var chatRoomCharacter = SampleData.characters[0]
    @State private var previousScreen: AppScreen = .explore
    @State private var followingReturnScreen: AppScreen = .chat
    @State private var chatRoomReturnScreen: AppScreen = .chat
    @State private var videoCallReturnScreen: AppScreen = .chat

    private var showsBottomBar: Bool {
        switch screen {
        case .chatRoom, .videoCall, .following, .profile:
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
                mode: $exploreMode,
                posts: $posts,
                feedFilter: $feedFilter,
                onSearch: { screen = .search },
                onProfile: openProfile,
                onChat: openChat,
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
                onOpenAppSettings: { screen = .settingsDetail }
            )

        case .settingsDetail:
            SettingsDetailView(onBack: { screen = .settings })

        case .profile:
            ProfileView(
                character: profileCharacter,
                onBack: { screen = previousScreen },
                onChat: { openChat(profileCharacter) },
                onVideoCall: { openVideoCall(profileCharacter) }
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
                onVideoCall: openVideoCall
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
                onBack: { screen = videoCallReturnScreen }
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
        activeTab = tab
        switch tab {
        case .explore:
            exploreMode = .swipe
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
    }
}

#Preview {
    ContentView()
}

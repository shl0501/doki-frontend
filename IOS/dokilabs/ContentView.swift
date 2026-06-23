import SwiftUI

struct ContentView: View {
    @State private var screen: AppScreen = .feed
    @State private var activeTab: NavTab = .feed
    @State private var posts = SampleData.initialPosts
    @State private var feedFilter = FeedView.FeedFilter.all
    @State private var searchQuery = ""
    @State private var profileCharacter = SampleData.characters[0]
    @State private var chatRoomCharacter = SampleData.characters[0]
    @State private var previousScreen: AppScreen = .feed
    @State private var followingReturnScreen: AppScreen = .chat
    @State private var chatRoomReturnScreen: AppScreen = .chat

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
        case .feed:
            FeedView(
                posts: $posts,
                feedFilter: $feedFilter,
                onSearch: { screen = .search },
                onProfile: openProfile
            )

        case .search:
            SearchView(
                onBack: { screen = .feed },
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

        case .swipe:
            SwipeView(
                onProfile: openProfile,
                onChat: openChat
            )

        case .shorts:
            ShortsView(onProfile: openProfile)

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
                onChat: { openChat(profileCharacter) }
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
                }
            )

        case .following:
            FollowingListView(onBack: { screen = followingReturnScreen })

        case .chatRoom:
            ChatRoomView(
                character: chatRoomCharacter,
                onBack: { screen = chatRoomReturnScreen },
                onVideoCall: { screen = .videoCall }
            )

        case .videoCall:
            VideoCallView(
                character: chatRoomCharacter,
                onBack: { screen = .chatRoom }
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

    private func handleNav(_ tab: NavTab) {
        activeTab = tab
        switch tab {
        case .feed:
            screen = .feed
        case .swipe:
            screen = .swipe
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

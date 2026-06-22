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

    private var showsBottomBar: Bool {
        switch screen {
        case .chatRoom, .videoCall, .following:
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
            SwipeView(onProfile: openProfile)

        case .profile:
            ProfileView(
                character: profileCharacter,
                onBack: { screen = previousScreen }
            )

        case .chat:
            ChatListView(
                onFollowing: { screen = .following },
                onRoom: { character in
                    chatRoomCharacter = character
                    screen = .chatRoom
                }
            )

        case .following:
            FollowingListView(onBack: { screen = .chat })

        case .chatRoom:
            ChatRoomView(
                character: chatRoomCharacter,
                onBack: { screen = .chat },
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

    private func handleNav(_ tab: NavTab) {
        activeTab = tab
        switch tab {
        case .feed:
            screen = .feed
        case .swipe:
            screen = .swipe
        case .chat:
            screen = .chat
        case .profile:
            profileCharacter = SampleData.characters[0]
            previousScreen = .profile
            screen = .profile
        }
    }
}

#Preview {
    ContentView()
}

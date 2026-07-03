import SwiftUI

struct ExploreView: View {
    @Binding var mode: ExploreMode
    @Binding var posts: [Post]
    @Binding var feedFilter: FeedView.FeedFilter
    let onSearch: () -> Void
    let onProfile: (Character) -> Void
    let onChat: (Character) -> Void
    let onVideoCall: (Character) -> Void

    enum ExploreMode: String, CaseIterable {
        case swipe = "스와이프"
        case feed = "전체"
    }

    var body: some View {
        Group {
            switch mode {
            case .swipe:
                ZStack(alignment: .top) {
                    SwipeView(
                        onProfile: onProfile,
                        onChat: onChat,
                        onVideoCall: onVideoCall
                    )
                    modePicker(isOnDarkBackground: true)
                        .padding(.horizontal, 20)
                        .padding(.top, 12)
                }
            case .feed:
                VStack(spacing: 0) {
                    modePicker(isOnDarkBackground: false)
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                        .padding(.bottom, 8)
                        .background(AppTheme.background)

                    FeedView(
                        posts: $posts,
                        feedFilter: $feedFilter,
                        onSearch: onSearch,
                        onProfile: onProfile
                    )
                }
            }
        }
    }

    private func modePicker(isOnDarkBackground: Bool) -> some View {
        HStack(spacing: 4) {
            ForEach(ExploreMode.allCases, id: \.self) { item in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        mode = item
                    }
                } label: {
                    Text(item.rawValue)
                        .font(.app(12, weight: .semibold))
                        .foregroundStyle(
                            mode == item
                                ? (isOnDarkBackground ? .white : .white)
                                : (isOnDarkBackground ? .white.opacity(0.6) : AppTheme.secondaryText)
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background(
                            mode == item
                                ? (isOnDarkBackground ? Color.white.opacity(0.25) : AppTheme.primaryText)
                                : Color.clear,
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(
            isOnDarkBackground ? Color.black.opacity(0.35) : AppTheme.mutedFill,
            in: Capsule()
        )
    }
}

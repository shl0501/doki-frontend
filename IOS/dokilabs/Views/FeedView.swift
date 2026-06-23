import SwiftUI

struct FeedView: View {
    @Binding var posts: [Post]
    @Binding var feedFilter: FeedFilter
    let onSearch: () -> Void
    let onProfile: (Character) -> Void

    enum FeedFilter: String, CaseIterable {
        case all = "전체"
        case follow = "팔로우"
    }

    private var sortedPosts: [Post] {
        posts.sorted { lhs, rhs in
            let lhsHasImages = !lhs.imageNames.isEmpty
            let rhsHasImages = !rhs.imageNames.isEmpty
            if lhsHasImages != rhsHasImages {
                return lhsHasImages
            }
            return lhs.id < rhs.id
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("피드")
                    .font(.app(26, weight: .bold))
                    .foregroundStyle(AppTheme.primaryText)

                Spacer()

                HStack(spacing: 8) {
                    TopIconButton(title: "검색", systemImage: "magnifyingglass", action: onSearch)
                    TopIconButton(title: "알림", systemImage: "bell", action: {})
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 8)
            .background(AppTheme.background)

            HStack(spacing: 4) {
                ForEach(FeedFilter.allCases, id: \.self) { tab in
                    Button {
                        feedFilter = tab
                    } label: {
                        Text(tab.rawValue)
                            .font(.app(12, weight: .semibold))
                            .foregroundStyle(feedFilter == tab ? .white : AppTheme.secondaryText)
                            .frame(maxWidth: .infinity)
                            .frame(height: 34)
                            .background(feedFilter == tab ? AppTheme.primaryText : Color.clear, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .background(AppTheme.mutedFill, in: Capsule())
            .padding(.horizontal, 20)
            .padding(.bottom, 12)

            ScrollView {
                if posts.isEmpty {
                    Text("포스트가 없습니다")
                        .font(.app(14))
                        .foregroundStyle(AppTheme.secondaryText)
                        .padding(.top, 80)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(sortedPosts) { post in
                            PostCardView(
                                post: post,
                                character: SampleData.character(named: post.characterName),
                                onLike: {
                                    if let index = posts.firstIndex(where: { $0.id == post.id }) {
                                        posts[index].liked.toggle()
                                    }
                                },
                                onProfile: {
                                    onProfile(SampleData.character(named: post.characterName))
                                }
                            )
                        }
                    }
                }
            }
        }
        .background(AppTheme.background)
    }
}

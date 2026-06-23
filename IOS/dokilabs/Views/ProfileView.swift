import SwiftUI

struct ProfileView: View {
    let character: Character
    let onBack: () -> Void
    let onChat: () -> Void

    @State private var profileTab: ProfileTab = .posts

    private enum ProfileTab: String, CaseIterable {
        case posts = "게시글"
        case highlights = "하이라이트"
    }

    private let avatarSize: CGFloat = 72

    var body: some View {
        GeometryReader { outer in
            let heroHeight = outer.size.height

            ZStack(alignment: .top) {
                Color.black.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 0) {
                        heroWithOverlay(height: heroHeight)

                        feedSection
                            .background(Color.black)
                            .padding(.bottom, 32)
                    }
                }
                .coordinateSpace(name: "profileScroll")
                .ignoresSafeArea(edges: .top)

                backButton
            }
        }
        .background(Color.black)
    }

    // MARK: - Hero + 프로필 정보 (사진 위에 자연스럽게)

    private func heroWithOverlay(height: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            ParallaxCoverHeader(character: character, height: height)

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .bottom, spacing: 12) {
                    profileAvatar

                    Spacer()

                    HStack(spacing: 8) {
                        pillButton("팔로잉", prominent: true)
                        pillButton("채팅", icon: "message.fill", action: onChat)
                        shareButton
                    }
                }
                .padding(.bottom, 16)

                Text(character.name)
                    .font(.app(22, weight: .bold))
                    .foregroundStyle(.white)

                Text("@\(character.handle)")
                    .font(.app(13))
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.top, 4)
                    .padding(.bottom, 16)

                HStack(spacing: 24) {
                    statBlock(value: character.followers, label: "팔로워")
                    statBlock(value: "\(character.posts)", label: "게시글")
                    statBlock(value: "17.2만", label: "좋아요")
                }
                .padding(.bottom, 16)

                ExpandableBioText(text: character.desc, lightStyle: true)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 28)
        }
        .frame(height: height)
    }

    // MARK: - 피드 영역 (탭 + 그리드)

    private var feedSection: some View {
        VStack(spacing: 0) {
            tabBar
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 12)

            tabContent
                .padding(.horizontal, 16)
        }
    }

    private var profileAvatar: some View {
        Group {
            if let imageName = AppMedia.profileImageName(for: character.name) {
                Image(imageName)
                    .resizable()
                    .scaledToFill()
            } else {
                CharacterArtwork(character: character, isCircle: true, useProfileImage: false)
            }
        }
        .frame(width: avatarSize, height: avatarSize)
        .clipShape(Circle())
        .overlay { Circle().stroke(.white.opacity(0.6), lineWidth: 2.5) }
    }

    private var shareButton: some View {
        Button {} label: {
            Image(systemName: "arrow.up.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(.white.opacity(0.15), in: Circle())
                .overlay { Circle().stroke(.white.opacity(0.5), lineWidth: 1.5) }
        }
        .buttonStyle(.plain)
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(ProfileTab.allCases, id: \.self) { tab in
                Button { profileTab = tab } label: {
                    Text(tab.rawValue)
                        .font(.app(13, weight: .bold))
                        .foregroundStyle(profileTab == tab ? .white : .white.opacity(0.4))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(
                            profileTab == tab ? Color.white.opacity(0.2) : Color.clear,
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(.white.opacity(0.1), in: Capsule())
        .overlay { Capsule().stroke(.white.opacity(0.15), lineWidth: 1) }
    }

    @ViewBuilder
    private var tabContent: some View {
        switch profileTab {
        case .posts:
            if character.name == "Vivian" {
                ProfileImageGrid(images: AppMedia.vivianAllFeedImages)
            } else {
                ProfilePlaceholderGrid(character: character)
            }
        case .highlights:
            if character.name == "Vivian" {
                ProfileVideoGrid(videos: AppMedia.highlightVideosExpanded)
            } else {
                ProfilePlaceholderGrid(character: character)
            }
        }
    }

    private var backButton: some View {
        HStack {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(.black.opacity(0.4), in: Circle())
            }
            .buttonStyle(.plain)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 54)
    }

    private func pillButton(
        _ title: String,
        icon: String? = nil,
        prominent: Bool = false,
        action: @escaping () -> Void = { }
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 12, weight: .semibold))
                }
                Text(title)
                    .font(.app(13, weight: .bold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, prominent ? 20 : 14)
            .frame(height: 36)
            .background(.white.opacity(prominent ? 0.25 : 0.15), in: Capsule())
            .overlay { Capsule().stroke(.white.opacity(0.5), lineWidth: 1.5) }
        }
        .buttonStyle(.plain)
    }

    private func statBlock(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.app(16, weight: .bold))
                .foregroundStyle(.white)
            Text(label)
                .font(.app(11))
                .foregroundStyle(.white.opacity(0.6))
        }
    }
}

// MARK: - Parallax Cover

private struct ParallaxCoverHeader: View {
    let character: Character
    let height: CGFloat

    var body: some View {
        GeometryReader { geo in
            let minY = geo.frame(in: .named("profileScroll")).minY
            let pullDown = max(minY, 0)
            let scrolled = max(-minY, 0)
            let overlayOpacity = min(Double(scrolled / 300), 0.8)

            ZStack {
                coverImage
                    .frame(width: geo.size.width, height: height + pullDown + 80)
                    .offset(y: minY > 0 ? -minY : -scrolled * 0.5)
                    .clipped()

                LinearGradient(
                    colors: [
                        .black.opacity(0.15),
                        .clear,
                        .black.opacity(0.45),
                        .black.opacity(0.88),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                Color.black.opacity(overlayOpacity)
            }
            .frame(width: geo.size.width, height: height + pullDown)
            .offset(y: minY > 0 ? -minY : 0)
        }
        .frame(height: height)
    }

    @ViewBuilder
    private var coverImage: some View {
        if let imageName = AppMedia.profileImageName(for: character.name) {
            Image(imageName)
                .resizable()
                .scaledToFill()
        } else {
            CharacterArtwork(character: character, useProfileImage: false)
        }
    }
}

// MARK: - Grids

private struct ProfileImageGrid: View {
    let images: [String]
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 3)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 2) {
            ForEach(Array(images.enumerated()), id: \.offset) { _, name in
                Color.clear
                    .aspectRatio(1, contentMode: .fit)
                    .overlay { Image(name).resizable().scaledToFill() }
                    .clipped()
            }
        }
    }
}

private struct ProfileVideoGrid: View {
    let videos: [String]
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 3)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 2) {
            ForEach(Array(videos.enumerated()), id: \.offset) { _, video in
                ProfileVideoCell(videoName: video)
            }
        }
    }
}

private struct ProfilePlaceholderGrid: View {
    let character: Character
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 3)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 2) {
            ForEach(0..<9, id: \.self) { _ in
                CharacterArtwork(character: character, useProfileImage: false)
                    .aspectRatio(1, contentMode: .fill)
                    .clipped()
            }
        }
    }
}

private struct ProfileVideoCell: View {
    let videoName: String
    @State private var isVisible = false

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                LoopingVideoPlayerView(
                    resourceName: videoName,
                    isPlaying: isVisible,
                    isMuted: true
                )
            }
            .clipped()
            .onAppear { isVisible = true }
            .onDisappear { isVisible = false }
    }
}

import SwiftUI

struct ProfileView: View {
    let character: Character
    let onBack: () -> Void
    let onChat: () -> Void
    let onVideoCall: () -> Void
    let onProfile: (Character) -> Void

    private let avatarSize: CGFloat = 72

    @State private var isFollowing = false
    @State private var followBurst = 0
    @State private var showCard = false

    var body: some View {
        GeometryReader { outer in
            // 히어로를 살짝 줄여 하단에 게시글이 미리 보이도록 → 자연스러운 스크롤 유도
            let heroHeight = outer.size.height - 40

            ZStack(alignment: .top) {
                Color.black.ignoresSafeArea()

                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            heroWithOverlay(height: heroHeight)

                            if isFollowing {
                                recommendedSection
                                    .id("recommended")
                                    .transition(.move(edge: .top).combined(with: .opacity))
                            }

                            postsSection
                                .background(Color.black)
                                .padding(.bottom, 32)
                        }
                    }
                    .coordinateSpace(name: "profileScroll")
                    .ignoresSafeArea(edges: .top)
                    .onChange(of: isFollowing) { _, following in
                        guard following else { return }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                            withAnimation(.easeInOut(duration: 0.55)) {
                                proxy.scrollTo("recommended", anchor: .center)
                            }
                        }
                    }
                }

                backButton

                HeartBurstEffect(trigger: followBurst)

                if showCard {
                    ZStack {
                        Color.black.opacity(0.65)
                            .ignoresSafeArea()
                            .onTapGesture { dismissCard() }

                        ProfileFlipCard(character: character)

                        VStack {
                            HStack {
                                Spacer()
                                Button(action: dismissCard) {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundStyle(.white)
                                        .frame(width: 40, height: 40)
                                        .background(.white.opacity(0.18), in: Circle())
                                }
                                .buttonStyle(.plain)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 24)
                        .padding(.top, 60)
                    }
                    .zIndex(2)
                    .transition(.opacity)
                }
            }
        }
        .background(Color.black)
    }

    private func toggleFollow() {
        withAnimation(.spring(response: 0.5, dampingFraction: 0.82)) {
            isFollowing.toggle()
        }
        if isFollowing { followBurst += 1 }
    }

    private func doubleTapLike() {
        if !isFollowing {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.82)) {
                isFollowing = true
            }
        }
        followBurst += 1
    }

    private func dismissCard() {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) {
            showCard = false
        }
    }

    private func heroWithOverlay(height: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            ParallaxCoverHeader(character: character, height: height)
                .onTapGesture(count: 2) { doubleTapLike() }

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .bottom, spacing: 12) {
                    profileAvatar

                    Spacer()

                    HStack(spacing: 10) {
                        followHeartButton
                        chatIconButton
                    }
                }
                .padding(.bottom, 16)

                Text(character.name)
                    .font(.app(22, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.bottom, 12)

                introButton
                    .padding(.bottom, 20)

                Button(action: onVideoCall) {
                    HStack(spacing: 8) {
                        Image(systemName: "video.fill")
                            .font(.system(size: 16, weight: .bold))
                        Text("영상통화하기")
                            .font(.app(16, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(AppTheme.callButtonGradient, in: Capsule())
                    .overlay { Capsule().stroke(.white.opacity(0.25), lineWidth: 1) }
                    .shadow(color: AppTheme.callGreen.opacity(0.28), radius: 12, y: 4)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 28)
        }
        .frame(height: height)
    }

    private var recommendedCharacters: [Character] {
        SampleData.characters.filter { $0.id != character.id }
    }

    private var recommendedSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.pink)
                Text("이런 캐릭터는 어때요?")
                    .font(.app(15, weight: .bold))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(recommendedCharacters) { item in
                        Button { onProfile(item) } label: {
                            VStack(spacing: 7) {
                                recommendAvatar(item)
                                    .frame(width: 66, height: 66)
                                    .clipShape(Circle())
                                    .overlay { Circle().stroke(.white.opacity(0.7), lineWidth: 2) }

                                Text(item.name)
                                    .font(.app(12, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.black)
    }

    @ViewBuilder
    private func recommendAvatar(_ item: Character) -> some View {
        if let imageName = AppMedia.profileImageName(for: item.name) {
            Image(imageName)
                .resizable()
                .scaledToFill()
        } else {
            CharacterArtwork(character: item, isCircle: true, useProfileImage: false)
        }
    }

    private var postsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 9) {
                Image(systemName: "square.grid.2x2.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white.opacity(0.85))

                Text("게시글")
                    .font(.app(18, weight: .bold))
                    .foregroundStyle(.white)
                    .tracking(1.5)

                Text("\(character.posts)")
                    .font(.app(12, weight: .bold))
                    .foregroundStyle(.white.opacity(0.6))
                    .padding(.horizontal, 8)
                    .frame(height: 22)
                    .background(.white.opacity(0.12), in: Capsule())

                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)

            Group {
                if character.name == "Vivian" {
                    ProfileImageGrid(images: AppMedia.vivianAllFeedImages)
                } else {
                    ProfilePlaceholderGrid(character: character)
                }
            }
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
        .padding(.horizontal, 10)
        .padding(.top, 8)
    }

    private var chatIconButton: some View {
        Button(action: onChat) {
            Image(systemName: "message.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .frame(width: 46, height: 46)
                .background(.black.opacity(0.3), in: Circle())
                .overlay { Circle().stroke(.white.opacity(0.5), lineWidth: 1.5) }
                .shadow(color: .black.opacity(0.35), radius: 8, y: 2)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }

    private var followHeartButton: some View {
        Button(action: toggleFollow) {
            Image(systemName: isFollowing ? "heart.fill" : "heart")
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(isFollowing ? .pink : .white)
                .symbolEffect(.bounce, value: isFollowing)
                .frame(width: 54, height: 54)
                .background(.black.opacity(0.35), in: Circle())
                .overlay {
                    Circle().stroke(isFollowing ? Color.pink.opacity(0.9) : .white.opacity(0.7), lineWidth: 2)
                }
                .shadow(color: (isFollowing ? Color.pink : .black).opacity(0.45), radius: 10, y: 3)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }

    private var introButton: some View {
        Button {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.78)) {
                showCard = true
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "person.text.rectangle.fill")
                    .font(.system(size: 16, weight: .semibold))

                VStack(alignment: .leading, spacing: 1) {
                    Text("프로필 소개")
                        .font(.app(14, weight: .bold))
                    Text("탭하여 프로필 카드 뒤집어 보기")
                        .font(.app(11))
                        .foregroundStyle(.white.opacity(0.7))
                }

                Spacer()

                Image(systemName: "arrow.trianglehead.2.clockwise.rotate.90")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .frame(height: 54)
            .frame(maxWidth: .infinity)
            .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 16))
            .overlay { RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.25), lineWidth: 1) }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Flip Card

private struct ProfileFlipCard: View {
    let character: Character

    @State private var shown = false
    @State private var angle: Double = 0   // 0 = 사진 면, 180 = 소개 면

    private let cardWidth: CGFloat = 345
    private let cardHeight: CGFloat = 560

    var body: some View {
        ZStack {
            photoFace
                .opacity(angle < 90 ? 1 : 0)

            introFace
                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                .opacity(angle >= 90 ? 1 : 0)
        }
        .frame(width: cardWidth, height: cardHeight)
        .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0))
        .rotation3DEffect(.degrees(shown ? 0 : 105), axis: (x: 0, y: 1, z: 0))
        .scaleEffect(shown ? 1 : 0.82)
        .opacity(shown ? 1 : 0)
        .shadow(color: .black.opacity(0.55), radius: 30, y: 14)
        .onTapGesture {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.72)) {
                angle = angle < 90 ? 180 : 0
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.72)) {
                shown = true
            }
        }
    }

    private var cardImage: some View {
        Group {
            if let imageName = AppMedia.profileImageName(for: character.name) {
                Image(imageName).resizable().scaledToFill()
            } else {
                CharacterArtwork(character: character, useProfileImage: false)
            }
        }
    }

    // 앞면: 캐릭터 사진 카드
    private var photoFace: some View {
        ZStack(alignment: .bottom) {
            cardImage
                .frame(width: cardWidth, height: cardHeight)
                .clipped()

            LinearGradient(
                colors: [.clear, .black.opacity(0.25), .black.opacity(0.9)],
                startPoint: .center,
                endPoint: .bottom
            )

            VStack(spacing: 8) {
                Text(character.name)
                    .font(.app(28, weight: .bold))
                    .foregroundStyle(.white)

                HStack(spacing: 6) {
                    Image(systemName: "hand.tap.fill")
                    Text("탭하여 소개 보기")
                }
                .font(.app(12, weight: .medium))
                .foregroundStyle(.white.opacity(0.8))
            }
            .padding(.bottom, 30)
        }
        .frame(width: cardWidth, height: cardHeight)
        .clipShape(RoundedRectangle(cornerRadius: 26))
        .overlay { RoundedRectangle(cornerRadius: 26).stroke(.white.opacity(0.25), lineWidth: 1) }
    }

    // 뒷면: 소개글만
    private var introFace: some View {
        VStack(alignment: .leading, spacing: 20) {
            Label("프로필 소개", systemImage: "sparkles")
                .font(.app(13, weight: .bold))
                .foregroundStyle(AppTheme.callGreen)

            ScrollView(showsIndicators: false) {
                Text(character.desc)
                    .font(.app(16))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineSpacing(7)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 6) {
                Image(systemName: "arrow.trianglehead.2.clockwise.rotate.90")
                Text("탭하면 카드가 뒤집혀요")
            }
            .font(.app(11))
            .foregroundStyle(.white.opacity(0.5))
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .padding(26)
        .frame(width: cardWidth, height: cardHeight, alignment: .topLeading)
        .background(Color(white: 0.11))
        .clipShape(RoundedRectangle(cornerRadius: 26))
        .overlay { RoundedRectangle(cornerRadius: 26).stroke(.white.opacity(0.18), lineWidth: 1) }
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

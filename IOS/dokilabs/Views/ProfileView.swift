import AVFoundation
import SwiftUI

struct ProfileView: View {
    let character: Character
    let onBack: () -> Void
    let onChat: () -> Void
    let onVideoCall: () -> Void
    let onProfile: (Character) -> Void

    @State private var isFollowing = false
    @State private var followBurst = 0
    @State private var showCard = false
    // 서버 프로필 사진(GET /api/v1/characters/{id}). 못 받으면 nil로 두고 기존 폴백을 쓴다.
    @State private var photoURL: URL?
    /// 이름 아래 한 줄(나이 · 직업). 프로필 상세를 이미 부르므로 같이 받아 쓴다.
    @State private var profileDetail: CharacterProfileDetail?

    private var profileSubtitle: String? {
        guard let d = profileDetail else { return nil }
        let parts = [d.age.map { "\($0)세" }, d.job].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
    // 프로필 하단 게시글(갤러리). 목데이터 대신 서버에서 받는다.
    @State private var posts: [GalleryPost] = []
    @State private var isLoadingPosts = true
    // 확대해서 보고 있는 게시글 위치. nil이면 그리드만 보인다.
    @State private var viewerIndex: Int?
    /// 잠긴 채팅을 눌렀을 때 이유를 잠깐 띄운다.
    @State private var chatLockedToast = false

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

                if chatLockedToast {
                    VStack {
                        Spacer()
                        HStack(spacing: 7) {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 11, weight: .bold))
                            Text("여자친구가 되면 채팅할 수 있어요")
                                .font(.app(13, weight: .semibold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                        .background(.black.opacity(0.82), in: Capsule())
                        .overlay { Capsule().stroke(.white.opacity(0.15), lineWidth: 1) }
                        .padding(.bottom, 120)
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(3)
                    .allowsHitTesting(false)
                }

                if showCard {
                    ZStack {
                        Color.black.opacity(0.65)
                            .ignoresSafeArea()
                            .onTapGesture { dismissCard() }

                        ProfileFlipCard(character: character, photoURL: photoURL)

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
        .task(id: character.id) { await loadProfileMedia() }
        .task(id: character.id) { await loadPosts() }
        .fullScreenCover(isPresented: Binding(
            get: { viewerIndex != nil },
            set: { if !$0 { viewerIndex = nil } }
        )) {
            GalleryViewer(posts: posts, startIndex: viewerIndex ?? 0) { viewerIndex = nil }
                .preferredColorScheme(.dark)
        }
    }

    private func loadPosts() async {
        guard let cid = Int(character.id) else { isLoadingPosts = false; return }
        defer { isLoadingPosts = false }
        posts = (try? await GalleryAPI.fetch(characterID: cid)) ?? []
    }

    private var postsEmptyState: some View {
        VStack(spacing: 6) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 26))
                .foregroundStyle(.white.opacity(0.3))
            Text("아직 올라온 게시글이 없어요")
                .font(.app(12))
                .foregroundStyle(.white.opacity(0.5))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
    }

    private func loadProfileMedia() async {
        guard let cid = Int(character.id) else { return }
        do {
            let detail = try await CharacterProfileAPI.fetch(characterID: cid)
            profileDetail = detail
            photoURL = detail.photoURL
        } catch {
            // 실패 시 폴백(CharacterArtwork) 유지
        }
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
            ParallaxCoverHeader(character: character, height: height, photoURL: photoURL)
                .onTapGesture(count: 2) { doubleTapLike() }

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 7) {
                            Text(character.name)
                                .font(.app(24, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)

                            if isGirlfriend {
                                HStack(spacing: 3) {
                                    Image(systemName: "heart.fill")
                                        .font(.system(size: 8, weight: .bold))
                                    Text("여자친구")
                                        .font(.app(10, weight: .bold))
                                }
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8)
                                .frame(height: 20)
                                .background(Self.romance, in: Capsule())
                                .shadow(color: Self.romance.opacity(0.5), radius: 5, y: 1)
                            }
                        }

                        if let subtitle = profileSubtitle {
                            Text(subtitle)
                                .font(.app(12, weight: .medium))
                                .foregroundStyle(.white.opacity(0.75))
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 8)

                    followHeartButton
                    chatIconButton
                }
                .padding(.bottom, 10)

                introButton
                    .padding(.bottom, 10)

                relationshipCallCard
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 14)
        }
        .frame(height: height)
    }

    // MARK: - 관계 스테이지 + 통화 도전

    /// 3단계 이름. 사용자가 "총 3단계구나"를 한눈에 알도록 전부 노출한다.
    private static let stageNames = RelationshipStage.names

    /// 통화 1회(도전) 비용. 과금이 아직 구현 전이라 임시값 —
    /// 서버가 가격을 내려주면 이 상수 대신 그 값을 쓴다.
    private static let callCreditCost = 100

    /// 현재 스테이지(1~3). 서버가 아직 안 내려주므로 nil = 아직 도전 전.
    /// GET /characters/{id}에 stage가 생기면 이 한 줄만 바꾸면 된다.
    private var stageIndex: Int? { RelationshipStage.index(for: character.id) }

    private var isGirlfriend: Bool { stageIndex == 3 }

    /// 스테이지 사다리 + 도전 버튼을 한 덩어리로. 버튼은 '무엇을 하는가'만 말하고
    /// 관계 상태는 그 위에 둔다 — 버튼 하나가 두 가지 일을 하면 눌렀을 때가 흐려진다.
    private var relationshipCallCard: some View {
        VStack(spacing: 10) {
            // 여자친구는 이름 옆 뱃지가 관계를 말하므로 사다리를 감춘다.
            if !isGirlfriend {
                stageLadder
            }

            Button(action: onVideoCall) {
                HStack(spacing: 8) {
                    Image(systemName: "video.fill")
                        .font(.system(size: 16, weight: .bold))
                    Text(callButtonTitle)
                        .font(.app(16, weight: .bold))

                    Spacer()

                    HStack(spacing: 4) {
                        Image(systemName: "diamond.fill")
                            .font(.system(size: 10, weight: .bold))
                        Text("\(Self.callCreditCost)")
                            .font(.app(13, weight: .bold))
                    }
                    .foregroundStyle(.white.opacity(0.92))
                    .padding(.horizontal, 9)
                    .frame(height: 24)
                    .background(.black.opacity(0.22), in: Capsule())
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(AppTheme.callButtonGradient, in: Capsule())
                .overlay { Capsule().stroke(.white.opacity(0.25), lineWidth: 1) }
                .shadow(color: AppTheme.callGreen.opacity(0.28), radius: 12, y: 4)
            }
            .buttonStyle(.plain)

        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background {
            RoundedRectangle(cornerRadius: 22)
                .fill(.black.opacity(0.35))
                .overlay {
                    // 여자친구일 때만 카드 자체가 장미빛으로 물든다 — 관계가 달라졌음을
                    // 문구보다 먼저 알아채게 하는 신호.
                    if isGirlfriend {
                        RoundedRectangle(cornerRadius: 22)
                            .fill(
                                LinearGradient(
                                    colors: [Self.romance.opacity(0.28), .clear],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    }
                }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 22)
                .stroke(
                    isGirlfriend ? Self.romance.opacity(0.55) : .white.opacity(0.14),
                    lineWidth: 1
                )
        }
        .shadow(
            color: isGirlfriend ? Self.romance.opacity(0.3) : .clear, radius: 16, y: 4
        )
    }

    private static let romance = Color(red: 1.0, green: 0.38, blue: 0.56)

    private var callButtonTitle: String {
        if isGirlfriend { return "여자친구와 통화하기" }
        return stageIndex == nil ? "영상통화 시작하기" : "영상통화 도전하기"
    }

    /// 스테이지를 다 올랐으면 사다리는 의미가 없다. 대신 도달한 관계를 못박아 보여준다.
    private var girlfriendBadge: some View {
        HStack(spacing: 8) {
            Image(systemName: "heart.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Self.romance)

            Text("여자친구")
                .font(.app(15, weight: .bold))
                .foregroundStyle(.white)

            Text("특별한 사이")
                .font(.app(11, weight: .medium))
                .foregroundStyle(.white.opacity(0.6))
        }
        .padding(.horizontal, 14)
        .frame(height: 34)
        .frame(maxWidth: .infinity)
        .background {
            Capsule().fill(Self.romance.opacity(0.18))
        }
        .overlay { Capsule().stroke(Self.romance.opacity(0.5), lineWidth: 1) }
    }

    /// 3단계를 이름까지 늘어놓은 사다리. 지나온 단계는 채워지고 마지막엔 잠금이 붙는다.
    private var stageLadder: some View {
        HStack(spacing: 0) {
            ForEach(Array(Self.stageNames.enumerated()), id: \.offset) { offset, name in
                let step = offset + 1
                let current = stageIndex ?? 0
                // 진행 중인 단계까지 색이 차되, 체크는 '끝낸' 단계에만 붙는다.
                let reached = step <= current
                let completed = step < current

                VStack(spacing: 5) {
                    ZStack {
                        Circle()
                            .fill(reached ? AppTheme.callGreen : .white.opacity(0.18))
                            .frame(width: 16, height: 16)

                        if step == 3, reached {
                            // 여자친구 도달 — 채팅이 열린 상태
                            Image(systemName: "message.fill")
                                .font(.system(size: 8, weight: .black))
                                .foregroundStyle(.white)
                        } else if completed {
                            Image(systemName: "checkmark")
                                .font(.system(size: 9, weight: .black))
                                .foregroundStyle(.white)
                        } else if step == 3 {
                            // 마지막 칸이 곧 채팅 해금 지점 — 자물쇠 대신 '잠긴 말풍선'
                            Image(systemName: "message.fill")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.white.opacity(0.45))
                        }
                    }

                    Text(name)
                        .font(.app(10, weight: reached ? .bold : .medium))
                        .foregroundStyle(reached ? .white : .white.opacity(0.55))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .overlay(alignment: .top) {
                    // 노드 사이를 잇는 선 — 사다리처럼 보여 '단계'임이 드러난다
                    if step < Self.stageNames.count {
                        Rectangle()
                            .fill(step < (stageIndex ?? 0) ? AppTheme.callGreen : .white.opacity(0.18))
                            .frame(height: 2)
                            .padding(.leading, 58)
                            .padding(.trailing, -58)
                            .offset(y: 7)
                    }
                }
            }
        }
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

                Text("\(posts.count)")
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
                if isLoadingPosts, posts.isEmpty {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 32)
                } else if posts.isEmpty {
                    postsEmptyState
                } else {
                    GalleryPostGrid(posts: posts) { post in
                        viewerIndex = posts.firstIndex(of: post) ?? 0
                    }
                }
            }
            .padding(.horizontal, 16)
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
        .padding(.horizontal, 10)
        .padding(.top, 8)
    }

    /// 채팅은 여자친구가 되어야 열린다. 잠겼을 때는 회색으로 비활성처럼 보이되,
    /// 눌리기는 해서 이유를 알려준다 — 아무 반응 없는 버튼이 제일 답답하다.
    private var chatIconButton: some View {
        Button {
            if isGirlfriend {
                onChat()
            } else {
                showChatLockedToast()
            }
        } label: {
            ZStack(alignment: .bottomTrailing) {
                Image(systemName: "message.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white.opacity(isGirlfriend ? 0.9 : 0.35))
                    .frame(width: 46, height: 46)
                    .background(.black.opacity(0.3), in: Circle())
                    .overlay {
                        Circle().stroke(
                            .white.opacity(isGirlfriend ? 0.5 : 0.22), lineWidth: 1.5
                        )
                    }
                    .shadow(color: .black.opacity(0.35), radius: 8, y: 2)

                if !isGirlfriend {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 8, weight: .black))
                        .foregroundStyle(.white.opacity(0.75))
                        .frame(width: 16, height: 16)
                        .background(Color(white: 0.25), in: Circle())
                        .overlay { Circle().stroke(.white.opacity(0.3), lineWidth: 1) }
                        .offset(x: 2, y: 2)
                }
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }

    private func showChatLockedToast() {
        withAnimation(.spring(response: 0.35)) { chatLockedToast = true }
        Task {
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            withAnimation(.easeOut(duration: 0.25)) { chatLockedToast = false }
        }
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

                Text("프로필 소개")
                    .font(.app(14, weight: .bold))

                Spacer()

                Image(systemName: "arrow.trianglehead.2.clockwise.rotate.90")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .frame(height: 42)
            .frame(maxWidth: .infinity)
            .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.25), lineWidth: 1) }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Flip Card

private struct ProfileFlipCard: View {
    let character: Character
    let photoURL: URL?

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
        RemoteCharacterImage(character: character, url: photoURL)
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
    let photoURL: URL?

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

    /// 사진이 아직 없거나 실패했을 때는 그냥 검게 둔다.
    ///
    /// 예전에는 색 그라데이션에 이름 첫 글자를 얹었는데, 그게 완성된 디자인처럼 보여서
    /// 사진으로 바뀌는 순간 화면이 튀었다. 헤더는 화면을 꽉 채우는 자리라 더 두드러진다.
    private var coverImage: some View {
        CachedAsyncImage(url: photoURL) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            Color.black
        }
    }
}

// MARK: - Grids

/// 서버 게시글 3열 그리드. 탭하면 확대해서 본다.
private struct GalleryPostGrid: View {
    let posts: [GalleryPost]
    var onSelect: (GalleryPost) -> Void = { _ in }
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 3)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 2) {
            ForEach(posts) { post in
                Button { onSelect(post) } label: {
                    Color.clear
                        .aspectRatio(1, contentMode: .fit)
                        .overlay {
                            // 영상 게시글은 대표 프레임을 뽑아 쓴다. AsyncImage 로 그리면
                            // 이미지 디코딩에 실패해 빈칸이 된다.
                            if let item = post.thumbnail, item.isVideo {
                                RemoteVideoPlayerView(
                                    videoURL: item.url, isPlaying: false, isMuted: true
                                )
                            } else {
                                CachedAsyncImage(url: post.thumbnailURL) { image in
                                    image.resizable().scaledToFill()
                                } placeholder: {
                                    Color.white.opacity(0.06)
                                }
                            }
                        }
                        .overlay(alignment: .topTrailing) {
                            if post.thumbnail?.isVideo == true {
                                Image(systemName: "play.circle.fill")
                                    .font(.system(size: 15))
                                    .foregroundStyle(.white.opacity(0.9))
                                    .shadow(color: .black.opacity(0.5), radius: 3)
                                    .padding(6)
                            }
                        }
                        .clipped()
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// 게시글 상세 — 세로로 넘기면 다른 게시글, 가로로 넘기면 같은 게시글의 다음 미디어.
///
/// 한 게시글이 미디어 여러 장을 묶는 단위라, 가로 스와이프를 게시글 이동에 쓰면
/// 두 축이 충돌한다. 그래서 가로는 묶음 안에서만 돌고 게시글 이동은 세로로 분리했다.
private struct GalleryViewer: View {
    let posts: [GalleryPost]
    let startIndex: Int
    let onClose: () -> Void

    @State private var likedIDs: Set<Int> = []
    @State private var burstTrigger = 0
    /// 지금 화면에 있는 게시글. 이 하나만 영상을 재생한다 — 여러 개가 동시에
    /// 소리를 내거나, 지나간 게시글이 뒤에서 계속 도는 걸 막는다.
    @State private var currentIndex = 0
    /// 게시글 안에서 지금 보고 있는 장(가로 페이지). 한 게시글에 영상이 여러 개면
    /// 보이는 것만 재생해야 한다.
    @State private var pageByPost: [Int: Int] = [:]
    /// 화면을 눌러 직접 멈춘 상태. 스크롤로 벗어나는 것과 구분해야 한다 —
    /// 돌아왔을 때 유저가 멈춰 둔 것인지 자동으로 멈춘 것인지 알아야 한다.
    @State private var pausedByTap = false
    /// 소리. 게시글은 유저가 눌러서 보는 콘텐츠라 기본은 소리를 켠다.
    @State private var muted = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(posts.enumerated()), id: \.offset) { offset, post in
                            postPage(post, isCurrent: offset == currentIndex)
                                .containerRelativeFrame(.vertical)
                                .id(offset)
                                .onScrollVisibilityChange(threshold: 0.6) { visible in
                                    if visible {
                                        currentIndex = offset
                                        // 다른 게시글로 넘어가면 멈춤을 푼다 — 앞 글에서
                                        // 멈춰 둔 것이 다음 글까지 따라오면 안 된다.
                                        pausedByTap = false
                                    } else {
                                        // 화면을 벗어난 글은 첫 장으로 되돌린다. 다시 왔을 때
                                        // 세 번째 사진부터 보이면 어디였는지 헷갈린다.
                                        pageByPost[post.id] = 0
                                    }
                                }
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging)
                .ignoresSafeArea()
                .onAppear {
                    currentIndex = startIndex
                    proxy.scrollTo(startIndex, anchor: .top)
                }
            }

            // 쇼츠와 같은 하트 연출
            HeartBurstEffect(trigger: burstTrigger)

            VStack {
                HStack {
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(.black.opacity(0.4), in: Circle())
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 60)
        }
        .onAppear { likedIDs = Set(posts.filter(\.liked).map(\.id)) }
    }

    /// 게시글 한 장 = 미디어 묶음(가로 캐러셀) + 설명 + 좋아요.
    private func postPage(_ post: GalleryPost, isCurrent: Bool) -> some View {
        let items = post.items

        let page = Binding(
            get: { pageByPost[post.id] ?? 0 },
            set: { pageByPost[post.id] = $0 }
        )

        return ZStack {
            TabView(selection: page) {
                ForEach(Array(items.enumerated()), id: \.element.id) { offset, item in
                    Group {
                    if item.isVideo {
                        // 사진과 같은 크기로 보이게 맞춘다(scaledToFit 과 같은 취급).
                        // isCurrent 가 false 로 내려가면 멈추고, 다시 돌아올 때 처음부터 튼다.
                        RemoteVideoPlayerView(
                            videoURL: item.url,
                            // 이 게시글이 화면에 있고, 그중 이 장을 보고 있고,
                            // 눌러서 멈춰 두지 않았을 때만 튼다.
                            isPlaying: isCurrent && page.wrappedValue == offset && !pausedByTap,
                            isMuted: muted,
                            videoGravity: .resizeAspect
                        )
                    } else {
                        CachedAsyncImage(url: item.url) { image in
                            image.resizable().scaledToFit()
                        } placeholder: {
                            ProgressView().tint(.white)
                        }
                    }
                    }
                    .tag(offset)
                }
            }
            // 미디어가 여러 장일 때만 페이지 점을 띄워 '묶음'임을 알린다
            .tabViewStyle(.page(indexDisplayMode: items.count > 1 ? .always : .never))
            // 더블탭을 먼저 달아야 한 번 탭이 두 번 탭을 가로채지 않는다.
            .onTapGesture(count: 2) { like(post) }
            .onTapGesture {
                guard currentItem(post)?.isVideo == true else { return }
                pausedByTap.toggle()
            }

            // 음소거는 지금 보고 있는 장이 영상일 때만 의미가 있다.
            if currentItem(post)?.isVideo == true {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button { muted.toggle() } label: {
                            Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 38, height: 38)
                                .background(.black.opacity(0.45), in: Circle())
                                .overlay { Circle().stroke(.white.opacity(0.22), lineWidth: 1) }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.trailing, 24)
                // 캡션 바(하단 44 + 높이)에 겹치지 않게 그 위로 띄운다.
                .padding(.bottom, 120)
            }

            // 눌러서 멈췄을 때만 표시한다. 자동으로 멈춘 건 화면 밖이라 보일 일이 없다.
            if pausedByTap, currentItem(post)?.isVideo == true {
                Image(systemName: "play.fill")
                    .font(.system(size: 54, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .shadow(color: .black.opacity(0.4), radius: 8, y: 2)
                    .allowsHitTesting(false)
            }

            VStack {
                Spacer()
                HStack(alignment: .top, spacing: 14) {
                    if let caption = post.caption, !caption.isEmpty {
                        Text(caption)
                            .font(.app(14))
                            .foregroundStyle(.white)
                            .lineSpacing(4)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        Spacer()
                    }

                    Button { like(post) } label: {
                        Image(systemName: likedIDs.contains(post.id) ? "heart.fill" : "heart")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(likedIDs.contains(post.id) ? .pink : .white)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 18))
                .padding(.horizontal, 20)
                .padding(.bottom, 44)
            }
        }
    }

    /// 지금 보고 있는 장. 탭이 영상에만 반응하도록 판별하는 데 쓴다.
    private func currentItem(_ post: GalleryPost) -> GalleryPost.Item? {
        let items = post.items
        let index = pageByPost[post.id] ?? 0
        return items.indices.contains(index) ? items[index] : nil
    }

    /// 좋아요는 낙관적으로 먼저 뒤집고 서버가 거절하면 되돌린다.
    /// 이미 눌린 상태에서 다시 누르면 해제 — 연출은 켤 때만 튄다.
    private func like(_ post: GalleryPost) {
        let wasLiked = likedIDs.contains(post.id)
        withAnimation(.spring(response: 0.3)) {
            if wasLiked { likedIDs.remove(post.id) } else { likedIDs.insert(post.id) }
        }
        if !wasLiked { burstTrigger += 1 }

        Task {
            let ok = await GalleryAPI.setLiked(galleryID: post.id, liked: !wasLiked)
            if !ok {
                if wasLiked { likedIDs.insert(post.id) } else { likedIDs.remove(post.id) }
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

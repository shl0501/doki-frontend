import AVFoundation
import SwiftUI

struct ProfileView: View {
    let character: Character
    @Environment(AuthManager.self) private var authManager
    /// 구매 시트에 올린 유료 게시글. nil 이면 시트가 닫혀 있다.
    @State private var purchaseTarget: PaidPurchaseTarget?
    @State private var showsReport = false
    @State private var showsBlockConfirm = false
    let onBack: () -> Void
    let onChat: () -> Void
    let onVideoCall: () -> Void
    let onProfile: (Character) -> Void

    @State private var isFollowing = false
    @State private var savingFollow = false
    @State private var followError = false
    @State private var followBurst = 0
    @State private var showCard = false
    // 서버 프로필 사진(GET /api/v1/characters/{id}). 못 받으면 nil로 두고 기존 폴백을 쓴다.
    @State private var photoURL: URL?
    /// 이름 아래 한 줄(나이 · 직업). 프로필 상세를 이미 부르므로 같이 받아 쓴다.
    @State private var profileDetail: CharacterProfileDetail?

    private var profileSubtitle: String? {
        guard let d = profileDetail else { return nil }
        let parts = [d.age.map { LocaleStore.text("{n}세").replacingOccurrences(of: "{n}", with: "\($0)") }, d.job].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
    // 프로필 하단 게시글(갤러리). 목데이터 대신 서버에서 받는다.
    @State private var posts: [GalleryPost] = []
    @State private var isLoadingPosts = true
    // 확대해서 보고 있는 게시글 위치. nil이면 그리드만 보인다.
    @State private var viewerIndex: Int?

    /// 이 캐릭터의 숏츠. 영상 탭이 쓴다.
    @State private var shorts: [ShortItem] = []
    @State private var isLoadingShorts = true
    /// 전체화면 플레이어에 넘길 저장소. 이 캐릭터 것만 담는다.
    @StateObject private var shortsStore = ShortsStore()
    @AppStorage(LocaleStore.key) private var preferredLocale = LocaleStore.preferred
    @State private var playingShortID: Int?
    /// 잠긴 채팅을 눌렀을 때 이유를 잠깐 띄운다.
    @State private var chatLockedToast = false

    /// 프로필 하단을 공개분과 여자친구 전용으로 가른다.
    ///
    /// 예전에 게시글/숏츠로 갈랐던 것과는 축이 다르다. 그때는 **같은 공개 콘텐츠**를
    /// 둘로 쪼개서 올린 게 적을수록 양쪽이 다 비어 보였다. 이건 볼 수 있는 사람이
    /// 아예 달라서, 섞어 두면 잠긴 것과 안 잠긴 것이 한 그리드에 뒤엉킨다.
    private enum FeedTab {
        case all
        case girlfriendOnly
    }

    @State private var feedTab: FeedTab = .all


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

                            if isFollowing && !recommendedCharacters.isEmpty {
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

                        ProfileFlipCard(character: character, photoURL: photoURL, detail: profileDetail)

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
        .alert("관심 등록을 변경하지 못했어요", isPresented: $followError) {
            Button("확인", role: .cancel) {}
        } message: { Text("연결을 확인하고 다시 시도해 주세요.") }
        .task(id: "\(character.id):\(preferredLocale)") { await loadProfileMedia() }
        .task(id: "\(character.id):\(preferredLocale)") { await loadPosts() }
        .task(id: "\(character.id):\(preferredLocale)") { await loadShorts() }
        .fullScreenCover(isPresented: Binding(
            get: { viewerIndex != nil },
            set: { if !$0 { viewerIndex = nil } }
        )) {
            GalleryViewer(posts: posts, startIndex: viewerIndex ?? 0) { viewerIndex = nil }
                .preferredColorScheme(.dark)
        }
        .fullScreenCover(isPresented: Binding(
            get: { playingShortID != nil },
            set: { if !$0 { playingShortID = nil } }
        )) {
            // 이 캐릭터 것만 담은 저장소를 넘긴다. 안 넘기면 플레이어가 전체 피드를
            // 새로 불러와 다음 영상이 남의 것으로 이어진다.
            ShortsPlayerView(
                onProfile: onProfile,
                // 이 탭의 영상은 전부 이 캐릭터 것이라 어느 항목에서 걸든 상대는 같다.
                onVideoCall: { _ in onVideoCall() },
                onBack: { playingShortID = nil },
                startItemID: playingShortID,
                store: shortsStore
            )
            .preferredColorScheme(.dark)
        }
        .sheet(item: $purchaseTarget) { target in
            PaidContentSheet(
                target: target,
                isGuest: authManager.isGuest,
                onSignIn: { authManager.signOut() },
                onPurchased: {
                    // 숏츠와 같은 상품이라 둘 다 다시 받는다.
                    await loadPosts()
                    await loadShorts()
                },
                onClose: { purchaseTarget = nil }
            )
            .preferredColorScheme(.dark)
        }
    }

    /// 안 산 유료 게시글의 구매 시트를 연다.
    private func openPurchase(_ post: GalleryPost, offer: PaidOffer) {
        purchaseTarget = PaidPurchaseTarget(
            id: "post-\(post.id)",
            offer: offer,
            previewURL: post.lockedPreviewURL,
            characterName: character.name,
            characterPhotoURL: photoURL,
            isVideo: post.mediaTypes.first == "video"
        )
    }

    private func loadPosts() async {
        guard let cid = Int(character.id) else { isLoadingPosts = false; return }
        defer { isLoadingPosts = false }
        do {
            posts = try await GalleryAPI.fetch(characterID: cid)
        } catch {
            // 실패하면 '아직 올라온 게시물이 없어요'가 뜬다 — 정말 없는 것과
            // 구분이 안 되므로 여기서 남겨야 나중에 가릴 수 있다.
            AppTrace.record(error, context: "갤러리 cid=\(cid)")
            posts = []
        }
    }

    private func loadShorts() async {
        guard let cid = Int(character.id) else { isLoadingShorts = false; return }
        defer { isLoadingShorts = false }
        // limit 상한(50)을 넘겨 422 를 받고도 조용히 빈 목록이 되던 적이 있다.
        var response: ShortsListResponse?
        do {
            response = try await ShortsAPI.fetch(limit: 50, characterID: cid)
        } catch {
            AppTrace.record(error, context: "릴스 cid=\(cid)")
        }
        let mine = (response?.shorts ?? []).map(ShortItem.init(feed:))
        shorts = mine
        shortsStore.seed(mine)
    }

    private func emptyState(icon: String, text: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 26))
                .foregroundStyle(.white.opacity(0.65))
            Text(text)
                .font(.app(13, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
    }

    private func loadProfileMedia() async {
        guard let cid = Int(character.id) else { return }
        do {
            let detail = try await CharacterProfileAPI.fetch(characterID: cid)
            profileDetail = detail
            if !savingFollow { isFollowing = detail.isFollowing ?? false }
            photoURL = detail.photoURL
            // 이 캐릭터의 단계를 서버 값으로 맞춘다. 잠금·뱃지·고백 버튼이 이걸 본다.
            RelationshipStage.apply(characterID: character.id, detail: detail)
        } catch {
            // 실패 시 폴백(CharacterArtwork) 유지
        }
    }

    private func toggleFollow() {
        guard !savingFollow, let id = Int(character.id) else { return }
        let previous = isFollowing
        savingFollow = true
        isFollowing.toggle()
        if isFollowing { followBurst += 1 }
        Task {
            let saved = await FollowActionAPI.setFollowed(characterID: id, followed: !previous)
            if !saved { isFollowing = previous; followError = true }
            savingFollow = false
        }
    }

    private func doubleTapLike() {
        if isFollowing { followBurst += 1 } else { toggleFollow() }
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
                                AppTagChip(
                                    text: "여자친구",
                                    systemImage: "heart.fill",
                                    style: .accent,
                                    height: 23
                                )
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

    /// 관계 단계 이름. 사용자가 "총 몇 단계구나"를 한눈에 알도록 전부 노출한다.
    /// 서버 카탈로그 label 이 우선이고, 못 받았으면 앱 기본 이름이다.
    private var stageNames: [String] { RelationshipStage.names(for: character.id) }

    /// 통화 1회(도전) 비용. 과금이 아직 구현 전이라 임시값 —
    /// 서버가 가격을 내려주면 이 상수 대신 그 값을 쓴다.
    // 서버 app_config(price.call_credit_cost)가 원본. 앱에 가격을 박아 두지 않는다.
    private static var callCreditCost: Int { PricingConfig.value("call_credit_cost") }

    /// 현재 스테이지(1~3). 서버가 아직 안 내려주므로 nil = 아직 도전 전.
    /// GET /characters/{id}에 stage가 생기면 이 한 줄만 바꾸면 된다.
    private var stageIndex: Int? {
        #if DEBUG
        if let raw = ProcessInfo.processInfo.environment["DOKILABS_DEBUG_RELATIONSHIP_STAGE"],
           let stage = Int(raw) {
            return min(max(stage, 1), RelationshipStage.girlfriend)
        }
        #endif
        return RelationshipStage.index(for: character.id)
    }

    private var isGirlfriend: Bool { stageIndex == RelationshipStage.girlfriend }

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
                    Image(systemName: callButtonIcon)
                        .font(.system(size: 16, weight: .bold))
                    Text(callButtonTitle)
                        .font(.app(16, weight: .bold))

                    Spacer()

                    if callEnabled {
                        HStack(spacing: 4) {
                            if Self.callCreditCost > 0 {
                                Image(systemName: "diamond.fill")
                                    .font(.system(size: 10, weight: .bold))
                                Text("\(Self.callCreditCost)")
                                    .font(.app(12, weight: .bold))
                                Text("크레딧")
                                    .font(.app(12, weight: .bold))
                            } else {
                                Text("무료")
                                    .font(.app(12, weight: .bold))
                            }
                        }
                        .foregroundStyle(.white.opacity(0.92))
                        .padding(.horizontal, 9)
                        .frame(height: 24)
                        .background(.black.opacity(0.22), in: Capsule())
                    }
                }
                .foregroundStyle(callEnabled ? .white : .white.opacity(0.55))
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background {
                    // 준비 안 된 캐릭터는 회색으로 눕힌다. 감추지 않는 이유는
                    // "곧 열린다"를 알리는 편이 아무것도 없는 것보다 낫기 때문이다.
                    // 초록은 이 앱에서 '기능으로서의 통화' 색이다. 여기서 거는 건
                    // 관계를 한 칸 올리려는 시도라, 탐색 카드와 같은 장미빛을 쓴다.
                    if callEnabled {
                        Capsule().fill(AppTheme.romancePinkAction)
                    } else {
                        Capsule().fill(.white.opacity(0.08))
                    }
                }
                .overlay { Capsule().stroke(.white.opacity(callEnabled ? 0.25 : 0.12), lineWidth: 1) }
                .shadow(color: .black.opacity(callEnabled ? 0.3 : 0), radius: 12, y: 4)
            }
            .buttonStyle(SpringPressButtonStyle())
            .disabled(!callEnabled)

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

    private static let romance = AppTheme.romancePink

    /// 서버가 준비됐다고 한 캐릭터만 통화를 연다. 응답이 오기 전에는 열어 둔다 —
    /// 잠깐 눌러도 서버가 다시 막으므로, 깜빡였다 열리는 쪽이 거슬린다.
    private var callEnabled: Bool { profileDetail?.callEnabled ?? true }

    /// 아직 여자친구가 아니면 이 통화는 그냥 통화가 아니라 미션이다.
    ///
    /// '영상통화 도전하기'는 무슨 일이 벌어지는지만 말하고 무엇을 걸고 하는지는
    /// 말하지 않는다. 바로 위 사다리가 '알아가는 중 → 썸타는 중 → 여자친구'라고
    /// 적어 두었으니, 버튼은 그 끝을 가리키면 된다. 탐색 카드와 같은 말이다.
    private var callButtonTitle: String {
        if isGirlfriend { return LocaleStore.text("여자친구와 통화하기") }
        guard callEnabled else { return LocaleStore.text("통화 준비 중") }
        return "여자친구 만들기"
    }

    /// 여자친구면 그냥 거는 전화라 카메라, 아니면 마음을 얻으러 가는 길이라 하트다.
    private var callButtonIcon: String {
        guard callEnabled else { return "video.slash.fill" }
        return isGirlfriend ? "video.fill" : "heart.fill"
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
                .font(.app(12, weight: .medium))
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

    /// 실제 관계 구조인 세 단계만 보여 준다. 완료·현재·다음은 모양과 색을 함께
    /// 바꿔 구분하고, 존재하지 않는 세부 퍼센트는 만들지 않는다.
    private var stageLadder: some View {
        HStack(spacing: 0) {
            ForEach(Array(stageNames.enumerated()), id: \.offset) { offset, name in
                let step = offset + 1
                let current = stageIndex ?? 0
                let reached = step <= current
                let completed = step < current
                let isCurrent = step == current

                VStack(spacing: 6) {
                    ZStack {
                        Circle()
                            .fill(reached ? AppTheme.romancePink : .white.opacity(0.16))
                            .frame(width: 28, height: 28)

                        if isCurrent {
                            Circle()
                                .stroke(.white, lineWidth: 2)
                                .frame(width: 32, height: 32)
                                .shadow(color: AppTheme.romancePink.opacity(0.45), radius: 8)
                        }

                        if completed {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .black))
                                .foregroundStyle(.white)
                        } else {
                            Text("\(step)")
                                .font(.app(12, weight: .black))
                                .foregroundStyle(reached ? .white : .white.opacity(0.62))
                        }
                    }

                    Text(LocalizedStringKey(name))
                        .font(.app(12, weight: reached ? .bold : .semibold))
                        .foregroundStyle(reached ? .white : .white.opacity(0.62))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .overlay(alignment: .top) {
                    // 연결은 작은 점으로만 표현하되, 세 단계보다 더 많은 단위가
                    // 있는 것처럼 보이지 않도록 노드는 정확히 세 개만 둔다.
                    if step < stageNames.count {
                        Capsule()
                            .stroke(
                                step < current ? AppTheme.romancePink : .white.opacity(0.18),
                                style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [1, 6])
                            )
                            .frame(height: 3)
                            .padding(.leading, 64)
                            .padding(.trailing, -64)
                            .offset(y: 13)
                    }
                }
            }
        }
    }

    /// 추천은 아직 서버가 안 준다. 가짜 캐릭터를 채워 넣느니 섹션을 비운다.
    private var recommendedCharacters: [Character] { [] }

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

    private func recommendAvatar(_ item: Character) -> some View {
        CharacterArtwork(character: item, isCircle: true, useProfileImage: false)
    }

    /// 게시물 하나로 합친 그리드.
    ///
    /// 예전에는 '게시물'과 '릴스' 탭으로 갈라 뒀다. 만드는 쪽에서는 갤러리 게시글과
    /// 숏츠가 다른 것이지만, 프로필을 보는 쪽에서는 **이 캐릭터가 올린 것**일 뿐이다.
    /// 탭을 넘겨야 절반이 보이는 구조라 올린 게 적을수록 텅 비어 보였다.
    ///
    /// 눌렀을 때 열리는 화면은 여전히 다르다 — 게시글은 묶음 뷰어로, 숏츠는 세로 플레이어로.
    private var postsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            feedTabBar

            Group {
                switch feedTab {
                case .all: allTab
                case .girlfriendOnly: girlfriendOnlyTab
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var feedTabBar: some View {
        HStack(spacing: 0) {
            feedTabButton(
                .all, title: LocaleStore.text("게시물"), icon: "square.grid.2x2.fill", count: feedTiles.count
            )
            feedTabButton(
                .girlfriendOnly,
                title: Self.girlfriendOnlyTitle,
                // 잠겨 있는 동안은 자물쇠가 곧 설명이다. 열리면 평범한 하트로 바꿔
                // '잠긴 곳'이 아니라 '우리 것'으로 읽히게 한다.
                icon: isGirlfriend ? "heart.fill" : "lock.fill",
                count: girlfriendOnlyTiles.count
            )
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }

    private func feedTabButton(
        _ target: FeedTab, title: String, icon: String, count: Int
    ) -> some View {
        let selected = feedTab == target

        return Button {
            withAnimation(.easeInOut(duration: 0.18)) { feedTab = target }
        } label: {
            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: icon)
                        .font(.system(size: 12, weight: .bold))
                    Text(title)
                        .font(.app(15, weight: .bold))
                    // 0은 적지 않는다. 빈 자리에 '0'을 달아 두면 고장처럼 읽힌다.
                    if count > 0 {
                        Text("\(count)")
                            .font(.app(12, weight: .bold))
                            .padding(.horizontal, 7)
                            .frame(height: 19)
                            .background(.white.opacity(selected ? 0.18 : 0.10), in: Capsule())
                    }
                }
                .foregroundStyle(.white.opacity(selected ? 1 : 0.45))

                Rectangle()
                    .fill(selected ? Color.white : Color.clear)
                    .frame(height: 2)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var allTab: some View {
        // 숏츠 로딩은 더 이상 이 탭을 좌우하지 않는다 — 게시물만 띄우므로,
        // 숏츠를 기다리면 이미 받은 게시물이 있는데도 스피너가 돈다.
        if isLoadingPosts, feedTiles.isEmpty {
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.vertical, 32)
        } else if feedTiles.isEmpty {
            emptyState(icon: "photo.on.rectangle.angled", text: LocaleStore.text("아직 올라온 게시물이 없어요"))
        } else {
            feedGrid(feedTiles)
        }
    }

    /// 여자친구가 아니면 잠금 안내만 보여 준다.
    ///
    /// 탭 자체를 숨기지 않는 이유는, 안 보이면 이런 게 있다는 걸 알 길이 없어서
    /// 관계를 올릴 이유가 안 생기기 때문이다. 채팅 잠금과 같은 방식이다.
    @ViewBuilder
    private var girlfriendOnlyTab: some View {
        if !isGirlfriend {
            girlfriendOnlyLocked
        } else if isLoadingPosts, girlfriendOnlyTiles.isEmpty {
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.vertical, 32)
        } else if girlfriendOnlyTiles.isEmpty {
            emptyState(icon: "heart.slash", text: LocaleStore.text("아직 너에게만 보여준 게 없어요"))
        } else {
            feedGrid(girlfriendOnlyTiles)
        }
    }

    private var girlfriendOnlyLocked: some View {
        VStack(spacing: 10) {
            Image(systemName: "lock.fill")
                .font(.system(size: 26))
                .foregroundStyle(.white.opacity(0.35))

            Text(LocaleStore.text("여자친구가 되면 너에게만 보여줄게"))
                .font(.app(13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.75))

            if girlfriendOnlyTiles.isEmpty {
                Text("통화로 관계를 올려보세요")
                    .font(.app(12))
                    .foregroundStyle(.white.opacity(0.68))
            } else {
                // 몇 개가 기다리는지 알려 준다. 빈 자물쇠보다 훨씬 당긴다.
                Text(LocaleStore.text("{n}개가 기다리고 있어요").replacingOccurrences(of: "{n}", with: "\(girlfriendOnlyTiles.count)"))
                    .font(.app(12))
                    .foregroundStyle(.white.opacity(0.68))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    private func feedGrid(_ tiles: [ProfileTile]) -> some View {
        ProfileFeedGrid(tiles: tiles) { tile in
            switch tile {
            case .post(let post):
                if let offer = post.paidOffer {
                    openPurchase(post, offer: offer)
                } else {
                    viewerIndex = posts.firstIndex(of: post) ?? 0
                }
            case .short(let item):
                playingShortID = item.id
            }
        }
    }

    /// 갤러리 게시글만 올린 순서대로(최신 먼저) 세운다.
    ///
    /// 숏츠는 여기 넣지 않는다. 한 영상을 게시글과 숏츠로 함께 올리면 둘이 같은
    /// 파일을 가리켜서, 합쳐 놓으면 프로필 그리드에 같은 영상이 두 번 뜬다.
    /// 숏츠는 숏츠 탭에서 보는 것으로 두고, 프로필은 게시물만 보여 준다.
    ///
    /// 시각이 없는 항목은 뒤로 보낸다. 앞에 두면 서버가 값을 안 준 것들이 최신인 척
    /// 맨 위를 차지한다.
    private var feedTiles: [ProfileTile] {
        // 숏츠는 공개 범위가 없다(전부 공개). 전용은 갤러리 글에서만 나온다.
        let open = posts.filter { !$0.isGirlfriendOnly }
        return sortedByRecency(open.map(ProfileTile.post))
    }

    /// 여자친구만 볼 수 있는 글. 잠겨 있어도 개수는 세어 탭에 띄운다 —
    /// 몇 개가 기다리는지 보여야 관계를 올릴 이유가 생긴다.
    private var girlfriendOnlyTiles: [ProfileTile] {
        sortedByRecency(posts.filter(\.isGirlfriendOnly).map(ProfileTile.post))
    }

    private func sortedByRecency(_ tiles: [ProfileTile]) -> [ProfileTile] {
        tiles.sorted { a, b in
            switch (a.createdAt, b.createdAt) {
            case let (x?, y?): x > y
            case (_?, nil): true
            case (nil, _?): false
            case (nil, nil): false
            }
        }
    }

    /// 여자친구 전용 탭 이름. 탭 라벨·잠금 문구·빈 상태가 모두 이 값을 쓴다.
    private static var girlfriendOnlyTitle: String { LocaleStore.text("너에게만") }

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

            // 신고·차단 — App Store 1.2. 캐릭터 단위 조치의 진입점.
            Menu {
                Button(role: .destructive) {
                    showsReport = true
                } label: {
                    Label("신고하기", systemImage: "exclamationmark.bubble")
                }
                Button(role: .destructive) {
                    showsBlockConfirm = true
                } label: {
                    Label("이 캐릭터 차단", systemImage: "hand.raised")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(.black.opacity(0.4), in: Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .sheet(isPresented: $showsReport) {
            ReportSheet(target: .character, targetID: Int(character.id) ?? 0)
        }
        // alert 로 띄운다. confirmationDialog 는 iOS 26 에서 누른 자리에 붙는
        // 팝오버로 그려져 말꼬리가 엉뚱한 곳에 생기고 화면을 덮는다.
        .alert("\(character.name.withParticle("을", "를")) 차단할까요?", isPresented: $showsBlockConfirm) {
            Button("취소", role: .cancel) {}
            Button("차단하기", role: .destructive) {
                guard let cid = Int(character.id) else { return }
                Task {
                    if await ModerationAPI.block(characterID: cid) {
                        onBack()
                    }
                }
            }
        } message: {
            Text("차단하면 이 캐릭터의 콘텐츠가 더 이상 표시되지 않습니다. 설정 > 차단 목록에서 해제할 수 있습니다.")
        }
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
    /// 서버 프로필 상세. 못 받았으면 nil 이고 뒷면은 소개글만 보인다.
    var detail: CharacterProfileDetail? = nil

    @State private var shown = false
    @State private var angle: Double = 0   // 0 = 사진 면, 180 = 소개 면

    private let cardWidth: CGFloat = 345
    private let cardHeight: CGFloat = 500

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

    /// "기본 정보" 줄. 값이 빈 항목은 뺀다.
    private var facts: [(label: LocalizedStringKey, value: String)] {
        guard let d = detail else { return [] }
        let all: [(LocalizedStringKey, String?)] = [
            ("MBTI", d.mbti),
            ("키", d.height),
            ("직업", d.job),
            ("취미", d.hobby),
            ("좋아하는 것", d.likes),
            ("좋아하는 음식", d.favoriteFoods),
            ("좋아하는 음료", d.favoriteDrink),
            ("싫어하는 것", d.dislikes),
            ("데이트 취향", d.idealDate),
            ("생활 습관", d.everydayHabit),
        ]
        return all.compactMap { label, raw in
            guard let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !value.isEmpty else { return nil }
            return (label, value)
        }
    }

    private func sectionTitle(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.app(12, weight: .bold))
            .foregroundStyle(.white.opacity(0.5))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var sectionDivider: some View {
        Rectangle()
            .fill(.white.opacity(0.12))
            .frame(height: 1)
    }

    private func factsSection(_ rows: [(label: LocalizedStringKey, value: String)]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("기본 정보")

            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(row.label)
                        .font(.app(13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.5))
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                        .frame(width: 88, alignment: .leading)

                    Text(row.value)
                        .font(.app(14))
                        .foregroundStyle(.white.opacity(0.92))
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func tmiSection(_ rows: [CharacterTMIItem]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("가까워지면 알게 되는 이야기")

            ForEach(Array(rows.enumerated()), id: \.offset) { _, item in
                Group {
                    if item.locked {
                        HStack(spacing: 8) {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 11, weight: .bold))
                            Text(LocaleStore.text("스테이지 {n} 완료 시 공개").replacingOccurrences(of: "{n}", with: "\(item.revealStage)"))
                                .font(.app(13, weight: .medium))
                        }
                        .foregroundStyle(.white.opacity(0.4))
                    } else {
                        Text(item.text ?? "")
                            .font(.app(14))
                            .foregroundStyle(.white.opacity(0.92))
                            .lineSpacing(4)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(
                    .white.opacity(item.locked ? 0.05 : 0.1),
                    in: RoundedRectangle(cornerRadius: 14)
                )
            }
        }
    }

    // 뒷면: 소개글 + (서버가 준 만큼) 기본 정보·TMI
    private var introFace: some View {
        VStack(alignment: .leading, spacing: 20) {
            Label("프로필 소개", systemImage: "sparkles")
                .font(.app(13, weight: .bold))
                .foregroundStyle(AppTheme.romancePink)

            ScrollView(showsIndicators: false) {
                let factRows = facts
                let tmiRows = detail?.tmiRows ?? []

                VStack(alignment: .leading, spacing: 20) {
                    Text(character.desc)
                        .font(.app(16))
                        .foregroundStyle(.white.opacity(0.92))
                        .lineSpacing(7)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if !factRows.isEmpty {
                        sectionDivider
                        factsSection(factRows)
                    }

                    if !tmiRows.isEmpty {
                        sectionDivider
                        tmiSection(tmiRows)
                    }
                }
            }

            HStack(spacing: 6) {
                Image(systemName: "arrow.trianglehead.2.clockwise.rotate.90")
                Text("탭하면 카드가 뒤집혀요")
            }
            .font(.app(12))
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

/// 프로필 그리드에 놓이는 한 칸. 게시글이거나 숏츠다.
enum ProfileTile: Identifiable {
    case post(GalleryPost)
    case short(ShortItem)

    /// 둘의 id 가 서로 다른 표에서 와서 겹칠 수 있다. 종류를 붙여 가른다.
    var id: String {
        switch self {
        case .post(let p): "post-\(p.id)"
        case .short(let s): "short-\(s.id)"
        }
    }

    var isVideo: Bool {
        switch self {
        case .post(let p): p.thumbnail?.isVideo == true
        case .short(let item): !item.isPhoto
        }
    }

    var createdAt: Date? {
        switch self {
        case .post(let p): p.createdAt
        case .short(let s): s.createdAt
        }
    }

    /// 아직 안 산 유료 칸이면 그 상품.
    var paidOffer: PaidOffer? {
        switch self {
        case .post(let p): p.paidOffer
        case .short(let s): s.paidOffer
        }
    }
}

/// 게시글과 숏츠를 한 그리드에 함께 놓는다.
///
/// 칸은 전부 정사각이다. 숏츠는 원래 9:16이지만 섞어 놓으면 줄이 들쭉날쭉해져서
/// 잘라 맞춘다 — 그리드는 훑는 자리라 비율보다 정렬이 중요하다.
struct ProfileFeedGrid: View {
    let tiles: [ProfileTile]
    var onSelect: (ProfileTile) -> Void = { _ in }
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 3)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 2) {
            ForEach(tiles) { tile in
                Button { onSelect(tile) } label: {
                    Color.clear
                        .aspectRatio(1, contentMode: .fit)
                        .overlay { thumbnail(tile) }
                        .overlay(alignment: .bottomLeading) {
                            // 안 산 유료 칸 — 자물쇠와 가격.
                            if let offer = tile.paidOffer { PaidPriceChip(price: offer.price) }
                        }
                        .overlay(alignment: .topTrailing) {
                            // 영상인지 한눈에 보이게. 숏츠와 영상 게시글 둘 다 붙는다.
                            if tile.isVideo {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(.white)
                                    .shadow(color: .black.opacity(0.5), radius: 3, y: 1)
                                    .padding(6)
                            }
                        }
                        .clipped()
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(accessibilityName(tile))
            }
        }
    }

    private func accessibilityName(_ tile: ProfileTile) -> String {
        let identity: String
        switch tile {
        case .post(let post): identity = post.caption?.isEmpty == false ? post.caption! : tile.id
        case .short(let item): identity = [item.characterName, item.caption.isEmpty ? tile.id : item.caption].joined(separator: ", ")
        }
        return [LocaleStore.text(tile.isVideo ? "영상" : "사진"), identity,
                tile.paidOffer == nil ? "" : LocaleStore.text("잠김")]
            .filter { !$0.isEmpty }.joined(separator: ", ")
    }

    @ViewBuilder
    private func thumbnail(_ tile: ProfileTile) -> some View {
        switch tile {
        case .post(let post) where post.items.isEmpty:
            // 잠긴 글은 원본 주소가 비어 온다. 서버가 준 흐린 미리보기를 깐다.
            CachedAsyncImage(url: post.lockedPreviewURL) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Color.white.opacity(0.06)
            }
        case .post(let post):
            // 영상 게시글은 대표 프레임을 뽑아 쓴다. CachedAsyncImage 로 그리면
            // 이미지 디코딩에 실패해 빈칸이 된다.
            //
            // **재생기를 세우지 않는다.** 예전에는 멈춘 `RemoteVideoPlayerView` 를 깔았는데,
            // 그러면 첫 프레임 한 장 보자고 칸마다 AVPlayer 가 하나씩 서서 원본 영상을
            // 연다. 아홉 칸이면 아홉 개가 같은 회선을 나눠 쓰니 격자가 다 그려질 때까지
            // 한참 걸렸다. 프레임 한 장만 뽑아 캐시에 남기면 두 번째부터는 네트워크를
            // 아예 안 쓴다 — 숏츠 칸이 이미 그렇게 하고 있다.
            if let item = post.thumbnail, item.isVideo {
                VideoThumbnailView(
                    resourceName: nil,
                    remoteURL: item.url,
                    thumbnailURL: nil,
                    // 뽑는 데 실패해도 칸이 비지 않게 깔아 두는 바탕색. 글마다 달라야
                    // 같은 색 칸이 줄줄이 붙지 않는다.
                    hue: Double(abs(post.id) % 12) / 12
                )
            } else {
                CachedAsyncImage(url: post.thumbnailURL) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Color.white.opacity(0.06)
                }
            }
        case .short(let item):
            VideoThumbnailView(
                resourceName: item.videoName,
                remoteURL: item.videoURL,
                thumbnailURL: item.thumbnailURL,
                hue: item.hue
            )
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

            // 쇼츠와 같은 자리·같은 모양의 뒤로가기. 예전에는 오른쪽 위 X 였는데,
            // 같은 성격의 전체화면인데 나가는 자리가 달라 매번 눈이 헤맸다.
            VStack {
                HStack {
                    Button(action: onClose) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 38, height: 38)
                            .background(.black.opacity(0.35), in: Circle())
                            .overlay { Circle().stroke(.white.opacity(0.2), lineWidth: 1) }
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 56)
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
                            // '보고 있는 장인가'와 '눌러서 멈췄나'는 따로 넘긴다.
                            // 앞은 되감기 신호, 뒤는 그 자리에서 멈추라는 신호다.
                            isPlaying: isCurrent && page.wrappedValue == offset,
                            isPaused: pausedByTap,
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
            // 기본 점은 끄고 직접 그린다.
            //
            // TabView 가 놓는 자리는 화면 맨 아래라, 설명과 좋아요 줄에 가려 보이지
            // 않았다. 색도 흰 점 하나뿐이라 밝은 사진 위에서는 사라진다. 사진 바로
            // 밑에, 어두운 판을 깔고 놓는다.
            .tabViewStyle(.page(indexDisplayMode: .never))
            // 더블탭을 먼저 달아야 한 번 탭이 두 번 탭을 가로채지 않는다.
            .onTapGesture(count: 2) { like(post) }
            .onTapGesture {
                guard currentItem(post)?.isVideo == true else { return }
                pausedByTap.toggle()
            }

            // 몇 장 중 몇 장째인지. 한 장뿐이면 알릴 것이 없다.
            if items.count > 1 {
                VStack {
                    Spacer()
                    HStack(spacing: 5) {
                        ForEach(items.indices, id: \.self) { offset in
                            Circle()
                                .fill(.white.opacity(page.wrappedValue == offset ? 1 : 0.35))
                                .frame(width: 6, height: 6)
                        }
                    }
                    .padding(.horizontal, 9)
                    .frame(height: 18)
                    .background(.black.opacity(0.35), in: Capsule())
                    .animation(.easeOut(duration: 0.2), value: page.wrappedValue)
                }
                .padding(.bottom, 100)
                .allowsHitTesting(false)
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
                // 하트(하단 44 + 높이 44) 바로 위에 놓는다.
                .padding(.bottom, 100)
            }

            // 눌러서 멈췄을 때만 표시한다. 자동으로 멈춘 건 화면 밖이라 보일 일이 없다.
            PausedIndicator(isPaused: pausedByTap && currentItem(post)?.isVideo == true)

            // 글 없이 사진·영상만 보여 준다. 예전에는 캡션과 하트를 검은 막대에 함께
            // 얹었는데, 글을 쓰지 않기로 하면서 막대까지 걷어 냈다 — 글이 빠진 자리에
            // 하트 하나만 얹힌 막대가 남으면 빈 상자처럼 보인다.
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    Button { like(post) } label: {
                        Image(systemName: likedIDs.contains(post.id) ? "heart.fill" : "heart")
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(likedIDs.contains(post.id) ? .pink : .white)
                            .shadow(color: .black.opacity(0.45), radius: 4, y: 1)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.trailing, 24)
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

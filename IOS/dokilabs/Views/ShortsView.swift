import AVFoundation
import SwiftUI


/// 쇼츠 탭 첫 화면 — 칸이 모두 같은 3열 격자.
/// 한 칸을 누르면 그 항목부터 기존 전체화면 플레이어가 열린다.
struct ShortsView: View {
    let onProfile: (Character) -> Void
    let onVideoCall: (Character) -> Void

    @State private var playingItemID: Int?
    @StateObject private var store = ShortsStore()
    @AppStorage(LocaleStore.key) private var preferredLocale = LocaleStore.preferred
    /// 격자를 몇 바퀴째 그리고 있는가. 바닥이 가까워지면 한 바퀴 더 붙인다.
    @State private var cycles = 1
    /// 같은 끝부분 타일들이 동시에 나타나도 다음 장을 한 번만 처리한다.
    @State private var isExtendingGrid = false

    private var items: [ShortItem] { store.items }

    /// 격자가 끝없이 이어지도록 목록을 바퀴 단위로 반복한다.
    /// 같은 칸이 바퀴마다 또 나오므로 바퀴별로 다른 uid 를 준다.
    private struct LoopedTile: Identifiable {
        let uid: Int
        let item: ShortItem
        var id: Int { uid }
    }

    private var tiles: [LoopedTile] {
        (0..<cycles).flatMap { cycle in
            items.map { LoopedTile(uid: cycle * 1_000_000_000 + $0.id, item: $0) }
        }
    }
    private let columnCount: CGFloat = 3
    /// 칸 사이에 두는 아주 얇은 흰 줄. 붙여 놓으면 어두운 사진끼리 경계가 사라져
    /// 한 장처럼 보이는데, 이 정도만 띄워도 칸이 갈린다.
    private let gap: CGFloat = 1.5

    /// 원본 비율과 무관하게 모든 타일은 같은 9:16 크기다.
    private func cellHeight(_ item: ShortItem, width: CGFloat) -> CGFloat {
        width * 16 / 9
    }

    private func staggered(_ tiles: [LoopedTile], columnCount: Int, width: CGFloat) -> [[LoopedTile]] {
        var columns = Array(repeating: [LoopedTile](), count: columnCount)
        for (index, tile) in tiles.enumerated() { columns[index % columnCount].append(tile) }
        return columns
    }

    @Environment(AuthManager.self) private var authManager

    var body: some View {
        GeometryReader { geo in
            // 나머지가 남으면 마지막 열과 오른쪽 끝 사이에 실금이 생긴다. 내림으로 폭을
            // 맞춘다.
            let cellW = ((geo.size.width - gap * (columnCount - 1)) / columnCount).rounded(.down)
            let columns = staggered(tiles, columnCount: Int(columnCount), width: cellW)

            ScrollView(showsIndicators: false) {
                // 3열 모두 같은 9:16 높이로 배치해 행 경계를 맞춘다.
                HStack(alignment: .top, spacing: gap) {
                    ForEach(Array(columns.enumerated()), id: \.offset) { _, column in
                        LazyVStack(spacing: gap) {
                            ForEach(column) { entry in
                                tile(entry.item, width: cellW, height: cellHeight(entry.item, width: cellW))
                                    .onAppear {
                                        // 끝에서 여섯 칸 앞에 닿으면 다음 장을 받아 두고,
                                        // 서버에 더 없으면 같은 목록을 한 바퀴 더 붙인다 —
                                        // 그래서 스크롤이 바닥에 닿는 일이 없다.
                                        Task { await extendGridIfNearEnd(at: entry.uid) }
                                    }
                            }
                        }
                    }
                }
                // 칸 사이로 비치는 색이 곧 그 줄의 색이다. 뒤가 어두우면 그냥 붙어
                // 보이므로 흰색을 깐다.
                .background(Color.white)
            }
        }
        .background {
            LinearGradient(
                colors: [
                    Color(red: 0.055, green: 0.055, blue: 0.070),
                    Color(red: 0.016, green: 0.016, blue: 0.024),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        }
        .overlay(alignment: .bottom) {
            ShortsFeedStatus(store: store).padding(.bottom, 16)
        }
        .task(id: preferredLocale) { await store.loadForSelectedLocale() }
        .fullScreenCover(item: Binding(
            get: { playingItemID.map(ShortsStart.init(id:)) },
            set: { playingItemID = $0?.id }
        )) { start in
            ShortsPlayerView(
                onProfile: onProfile,
                onVideoCall: onVideoCall,
                onBack: { playingItemID = nil },
                startItemID: start.id,
                store: store
            )
        }
    }

    /// 서버에 다음 장이 남았으면 그것을 먼저 붙인다. **더 없을 때만** 현재 전체 목록을
    /// 반복한다. 예전에는 `loadMore`를 시작하자마자 바퀴도 늘려 같은 12개가 먼저 보였다.
    @MainActor
    private func extendGridIfNearEnd(at uid: Int) async {
        guard !isExtendingGrid, !store.loadError,
              let index = tiles.firstIndex(where: { $0.uid == uid }),
              index >= max(tiles.count - 6, 0) else { return }

        isExtendingGrid = true
        defer { isExtendingGrid = false }

        let oldCount = items.count
        if store.hasMore {
            await store.loadMore()
        }
        // 새 항목이 붙었으면 그 새 끝에 도달할 때까지 반복하지 않는다.
        if items.count > oldCount { return }
        if !store.hasMore, !items.isEmpty {
            cycles += 1
        }
    }

    private func tile(_ item: ShortItem, width: CGFloat, height: CGFloat) -> some View {
        // 칸을 딱 붙여 깔기 때문에 둥근 모서리·테두리·그림자를 뺐다. 붙여 놓으면
        // 그것들이 칸 사이에 실금처럼 보여서, 없애야 그림이 이어져 보인다.
        Button {
            Track.shortsPlay(shortsID: item.id, characterID: item.characterID.map(String.init) ?? "")
            playingItemID = item.id
        } label: {
            Color.black
                .frame(width: width, height: height)
                .overlay {
                    if item.isPhoto, let photo = item.thumbnailURL ?? item.videoURL {
                        // 사진 쇼츠는 그 사진이 곧 썸네일이다. 예전에는 이것도 영상 취급해
                        // 첫 프레임을 뽑으려 했는데, png 를 영상으로 열 수는 없으니 언제나
                        // 실패해서 색 배경만 남았다.
                        CachedAsyncImage(url: photo) { image in
                            image.resizable().scaledToFill()
                        } placeholder: {
                            Color.white.opacity(0.06)
                        }
                    } else {
                        VideoThumbnailView(
                            resourceName: nil,
                            // 서버 썸네일이 없으면 영상 첫 프레임으로 떨어진다.
                            remoteURL: item.thumbnailURL == nil ? item.videoURL : nil,
                            thumbnailURL: item.thumbnailURL,
                            hue: item.hue,
                            contentMode: .fill,
                            usesBlackBackground: false
                        )
                    }
                }
                .overlay(alignment: .topTrailing) { mediaBadge(item) }
                .overlay(alignment: .bottomLeading) {
                    // 안 산 유료 편 — 자물쇠와 가격만. 누르면 플레이어에서 구매를 안내한다.
                    if let offer = item.paidOffer { PaidPriceChip(price: offer.price) }
                }
                .clipped()
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableTileStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([
            item.characterName,
            LocaleStore.text(item.isPhoto ? "사진" : "영상"),
            item.caption.isEmpty ? String(item.id) : item.caption,
            item.paidOffer == nil ? "" : LocaleStore.text("잠김")
        ].filter { !$0.isEmpty }.joined(separator: ", "))
    }

    /// 이 칸이 사진인지 영상인지.
    ///
    /// 격자에서는 둘이 똑같이 정지 화면이라, 눌러 보기 전에는 구분이 안 된다. 영상인 줄
    /// 알고 눌렀는데 사진이면 "안 재생된다"로 읽히고, 사진인 줄 알고 넘긴 것이 영상이면
    /// 볼 것을 놓친다. 표시는 오른쪽 위 한 곳에만 둔다 — 칸이 작아 두 개를 놓으면
    /// 그림보다 표시가 먼저 보인다.
    @ViewBuilder
    private func mediaBadge(_ item: ShortItem) -> some View {
        Image(systemName: item.isPhoto ? "photo.fill" : "play.fill")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(.white)
            .padding(5)
            .background(.black.opacity(0.32), in: Circle())
            .shadow(color: .black.opacity(0.45), radius: 3, y: 1)
            .padding(6)
    }
}

/// 누르는 동안만 살짝 눌리는 카드. 격자가 정적으로 보이지 않게 하는 최소한의 반응.
private struct PressableTileStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// fullScreenCover(item:)에 넘기기 위한 Identifiable 래퍼.
private struct ShortsStart: Identifiable {
    let id: Int
}

/// 게스트가 펼쳐 본 쇼츠를 센다.
///
/// 목록은 다 열어 둔다 — 세 칸만 보여 주면 볼 것이 없는 앱처럼 보여서, 무엇을 놓치는지
/// 조차 알 수 없다. 대신 **펼쳐서 본 편**을 세고 네 번째에 가입을 청한다.
///
/// 같은 편을 다시 봐도 한 번으로 센다. 위아래로 오가며 같은 편을 두 번 지나는 일이
/// 흔한데, 그걸 두 번으로 세면 두 편만 보고 벽을 만난다.
enum GuestShortsGate {
    /// 서버 app_config(guest.shorts_limit). 없으면 지금처럼 3편.
    static var limit: Int { max(1, RemoteConfig.int("guest.shorts_limit", fallback: 3)) }
    private static let key = "guest.shorts.opened"

    private static var opened: [Int] {
        UserDefaults.standard.array(forKey: key) as? [Int] ?? []
    }

    /// 이 편을 본 것으로 적고, 한도를 넘었는지 알려 준다.
    @discardableResult
    static func record(_ id: Int) -> Bool {
        var seen = opened
        if !seen.contains(id) {
            seen.append(id)
            UserDefaults.standard.set(seen, forKey: key)
        }
        return seen.count > limit
    }

    /// 로그인하면 셈을 지운다. 남겨 두면 계정을 만들고 들어와도 벽이 그대로 선다.
    static func reset() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}

struct ShortsPlayerView: View {

    let onProfile: (Character) -> Void
    let onVideoCall: (Character) -> Void
    var onBack: (() -> Void)? = nil
    var startItemID: Int? = nil
    /// 목록 화면에서 넘겨받은 저장소. 단독으로 열릴 때(설정 → 쇼츠)는 스스로 만든다.
    var store: ShortsStore? = nil

    @Environment(AuthManager.self) private var authManager
    @StateObject private var ownStore = ShortsStore()
    /// 게스트가 볼 만큼 봤다. 재생기 위를 덮는다.
    @State private var guestWall = false
    @State private var likedIDs: Set<Int> = []
    @State private var savingLikeIDs: Set<Int> = []
    @State private var likeError = false
    @State private var previewCharacter: Character?
    @State private var previewChat = false
    @State private var activeItemID: Int?
    @State private var isMuted = false
    /// 현재 편 전체 다운로드와 그 뒤 다섯 편의 순차 선다운로드.
    /// 카드가 바뀌면 취소해 새로 선택한 편에 자리를 먼저 내준다.
    @State private var downloadTask: Task<Void, Never>?
    /// 완전히 받은 파일만 재생기에 넘긴다. 원격 URL 이 들어갈 자리는 없다.
    @State private var localVideoURLs: [URL: URL] = [:]
    /// 구매 시트에 올린 편. nil 이면 시트가 닫혀 있다.
    @State private var purchaseTarget: PaidPurchaseTarget?

    private var feed: ShortsStore { store ?? ownStore }

    /// 누른 편부터 시작하되, 그 뒤에 아직 안 본 앞부분까지 붙여 전체를 한 바퀴 돈다.
    /// 예전에는 누른 편 앞부분을 버려서 목록 전체를 보기도 전에 뒤쪽 몇 편만 반복했다.
    private var items: [ShortItem] {
        let all = feed.items
        guard let startItemID, let start = all.firstIndex(where: { $0.id == startItemID })
        else { return all }
        return Array(all[start...]) + Array(all[..<start])
    }

    /// 마지막 편 다음에 첫 편이 이어지도록 목록을 바퀴 단위로 반복한다.
    ///
    /// ForEach 의 id 는 유일해야 하므로 같은 편이라도 바퀴마다 다른 uid 를 준다.
    /// 끝이 가까워지면 `cycles` 를 늘려 다음 바퀴를 뒤에 붙인다 — LazyVStack 이라
    /// 뒤에 붙는 건 지금 보는 화면을 건드리지 않는다.
    private struct LoopedShort: Identifiable {
        let uid: Int
        let item: ShortItem
        var id: Int { uid }
    }

    @State private var cycles = 1
    /// 빠르게 넘기는 동안 같은 다음 장 요청과 반복 추가가 겹치지 않게 막는다.
    @State private var isExtendingFeed = false

    private var pages: [LoopedShort] {
        (0..<cycles).flatMap { cycle in
            items.map { LoopedShort(uid: cycle * 1_000_000_000 + $0.id, item: $0) }
        }
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        ForEach(pages) { page in
                            ShortPageView(
                                item: page.item,
                                localVideoURL: preparedVideoURL(for: page.item),
                                isActive: activeItemID == page.uid && previewCharacter == nil,
                                isLiked: likedIDs.contains(page.item.id),
                                isMuted: isMuted,
                                onLike: { toggleLike(page.item.id) },
                                onToggleMute: { isMuted.toggle() },
                                onProfile: { previewCharacter = page.item.character },
                                onVideoCall: { onVideoCall(page.item.character) },
                                onBlocked: {
                                    // 서버 목록이 이미 걸러 주므로 새로 받기만 하면 사라진다.
                                    Task { await feed.load() }
                                },
                                onBuy: { openPurchase(page.item) }
                            )
                            .id(page.uid)
                            .frame(width: geo.size.width, height: geo.size.height)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging)
                .scrollBounceBehavior(.basedOnSize, axes: .vertical)
                .scrollPosition(id: $activeItemID, anchor: .top)
                .scrollClipDisabled(false)
                .clipped()

                topBar

                VStack {
                    Spacer()
                    ShortsFeedStatus(store: feed)
                        .padding(.bottom, 130)
                }

                // 뒤에서 영상이 계속 돌면 덮인 줄 모르고 기다리게 된다. 아예 가린다.
                if guestWall {
                    guestShortsWall
                        .transition(.opacity)
                }
            }
        }
        .background(.black)
        .clipped()
        .ignoresSafeArea()
        .task {
            await feed.load()
            likedIDs = Set(feed.items.filter(\.isLiked).map(\.id))
            // 목록에서 누른 항목이 없거나(설정에서 바로 들어옴) 서버 목록에 없으면 첫 편부터.
            // 첫 바퀴의 uid 는 item.id 와 같다.
            let wanted = startItemID.flatMap { id in items.first { $0.id == id }?.id }
            if activeItemID == nil { activeItemID = wanted ?? pages.first?.uid }
        }
        .onChange(of: feed.items.map { "\($0.id):\($0.isLiked)" }) { _, _ in
            likedIDs = Set(feed.items.filter(\.isLiked).map(\.id))
        }
        .fullScreenCover(item: $previewCharacter, onDismiss: { previewChat = false }) { character in
            if previewChat {
                ChatRoomView(character: character, onBack: { previewChat = false },
                    onVideoCall: { previewCharacter = nil; onVideoCall(character) })
            } else {
                ProfileView(character: character,
                    onBack: { previewCharacter = nil },
                    onChat: { previewChat = true },
                    onVideoCall: { previewCharacter = nil; onVideoCall(character) },
                    onProfile: { previewCharacter = $0 })
            }
        }
        .alert("좋아요를 변경하지 못했어요", isPresented: $likeError) {
            Button("확인", role: .cancel) {}
        }
        .sheet(item: $purchaseTarget) { target in
            PaidContentSheet(
                target: target,
                isGuest: authManager.isGuest,
                onSignIn: { authManager.signOut() },
                onPurchased: { await didPurchase(target) },
                onClose: { purchaseTarget = nil }
            )
            .preferredColorScheme(.dark)
        }
        .onChange(of: activeItemID) { _, id in
            Task { await extendFeedIfNearEnd(at: id) }
            prepareFullVideos(of: id)
            countForGuest(id)
        }
        .onDisappear {
            downloadTask?.cancel()
        }
    }

    /// 안 산 유료 편의 구매 시트를 연다. 상품 정보가 없는 편은 열지 않는다.
    private func openPurchase(_ item: ShortItem) {
        guard let offer = item.paidOffer else { return }
        purchaseTarget = PaidPurchaseTarget(
            id: "short-\(item.id)",
            offer: offer,
            previewURL: item.thumbnailURL,
            characterName: item.characterName,
            characterPhotoURL: item.photoURL,
            isVideo: !item.isPhoto
        )
    }

    /// 산 뒤 — 그 편만 다시 받아 원본 주소로 바꾸고, 보고 있던 자리에서 바로 받아 튼다.
    private func didPurchase(_ target: PaidPurchaseTarget) async {
        guard let item = feed.items.first(where: { "short-\($0.id)" == target.id }),
              let characterID = item.characterID else { return }
        await feed.refreshItem(id: item.id, characterID: characterID)
        prepareFullVideos(of: activeItemID)
    }

    /// 게스트가 이 편을 펼쳐 본 것으로 적는다. 네 번째면 가입을 청한다.
    private func countForGuest(_ uid: Int?) {
        guard authManager.isGuest,
              let uid,
              let item = pages.first(where: { $0.uid == uid })?.item
        else { return }
        if GuestShortsGate.record(item.id) {
            AppTrace.send("게스트 쇼츠 한도 도달 \(GuestShortsGate.limit)편")
            withAnimation(.easeOut(duration: 0.2)) { guestWall = true }
        }
    }

    /// 게스트가 쇼츠를 볼 만큼 봤을 때 덮는 화면.
    private var guestShortsWall: some View {
        ZStack {
            Color.black.opacity(0.94).ignoresSafeArea()
            VStack(spacing: 14) {
                Spacer()

                Image(systemName: "person.crop.circle.badge.plus")
                    .font(.system(size: 44, weight: .light))
                    .foregroundStyle(.white.opacity(0.5))
                    .padding(.bottom, 4)

                Text("여기까지가 미리보기예요")
                    .font(.app(20, weight: .bold))
                    .foregroundStyle(.white)

                Text(LocaleStore.text("게스트는 {n}편까지 펼쳐 볼 수 있어요.\n로그인하면 전부 이어서 볼 수 있어요.").replacingOccurrences(of: "{n}", with: "\(GuestShortsGate.limit)"))
                    .font(.app(14))
                    .foregroundStyle(.white.opacity(0.65))
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)

                Button {
                    // 게스트 세션을 접으면 앱이 로그인 화면으로 돌아간다.
                    authManager.signOut()
                } label: {
                    Text("로그인")
                        .font(.app(15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(AppTheme.accentBlue, in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 40)
                .padding(.top, 10)

                // 목록으로는 돌아갈 수 있다. 훑는 것까지 막으면 무엇을 놓치는지 볼 길이
                // 없어져서, 가입할 이유도 같이 사라진다.
                Button("목록으로") {
                    guestWall = false
                    onBack?()
                }
                .font(.app(15, weight: .semibold))
                .foregroundStyle(.white.opacity(0.5))
                .padding(.top, 4)

                Spacer()
            }
        }
    }

    private func remoteVideoURL(for item: ShortItem) -> URL? {
        guard !item.isPhoto else { return nil }
        return item.playbackURL
    }

    private func preparedVideoURL(for item: ShortItem) -> URL? {
        guard let remote = remoteVideoURL(for: item) else { return nil }
        return localVideoURLs[remote]
    }

    /// 이 편에 뜰 사진. 영상 게시물이면 없다.
    private func remotePhotoURL(for item: ShortItem) -> URL? {
        guard item.isPhoto else { return nil }
        return item.playbackURL
    }

    /// 현재 편을 끝까지 받은 뒤 로컬 파일로 재생하고, 다음 다섯 편도 같은 방식으로
    /// **한 편씩** 받는다. Range 요청이나 원격 URL 재생은 이 경로에 없다.
    ///
    /// 사진도 같은 줄에 넣는다. 예전에는 영상만 미리 받아서, 사진 게시물로 넘기면
    /// 그때부터 받기 시작해 정작 더 작은 사진이 더 오래 기다렸다. 게다가 사진은
    /// '다음 다섯 편'을 세는 칸도 차지하지 않아서, 바로 다음에 볼 사진을 건너뛰고
    /// 한참 뒤의 영상을 먼저 받는 일까지 생겼다.
    private func prepareFullVideos(of id: Int?) {
        downloadTask?.cancel()
        guard let id, let index = pages.firstIndex(where: { $0.uid == id }) else { return }

        // 영상은 파일로 받아 두고(nil 이 아닌 쪽), 사진은 이미지 캐시에 담는다.
        var targets: [(video: URL?, photo: URL?)] = []
        let current = pages[index].item
        if let v = remoteVideoURL(for: current) {
            targets.append((v, nil))
        } else if let ph = remotePhotoURL(for: current) {
            targets.append((nil, ph))
        }
        var upcomingCount = 0
        for page in pages.dropFirst(index + 1) where upcomingCount < 5 {
            if let remote = remoteVideoURL(for: page.item) {
                guard !targets.contains(where: { $0.video == remote }) else { continue }
                targets.append((remote, nil))
            } else if let photo = remotePhotoURL(for: page.item) {
                guard !targets.contains(where: { $0.photo == photo }) else { continue }
                targets.append((nil, photo))
            } else {
                continue
            }
            upcomingCount += 1
        }

        downloadTask = Task { @MainActor in
            for (position, target) in targets.enumerated() {
                // 사진은 이미지 캐시가 알아서 디스크에 남긴다. 실패해도 화면이
                // CachedAsyncImage 로 다시 받으므로 여기서 재시도하지 않는다.
                guard let remote = target.video else {
                    if let photo = target.photo {
                        _ = await ImageCache.shared.load(photo)
                    }
                    guard !Task.isCancelled else { return }
                    continue
                }
                guard !Task.isCancelled else { return }
                var prepared: URL?
                for attempt in 1...3 {
                    do {
                        prepared = try await ShortsMediaCache.shared.localURL(for: remote)
                        break
                    } catch is CancellationError {
                        return
                    } catch {
                        AppTrace.record(
                            error,
                            context: "쇼츠 전체 다운로드 \(attempt)/3 \(remote.lastPathComponent)"
                        )
                        guard attempt < 3 else { break }
                        try? await Task.sleep(for: .seconds(Double(attempt)))
                        guard !Task.isCancelled else { return }
                    }
                }

                guard let prepared else {
                    // 실패 UI를 띄우지 않는다. 현재 편이면 화면을 다운로드 대기 상태로
                    // 유지하고, 다음 편 실패면 그 뒤 선다운로드를 계속한다.
                    if position == 0 { return }
                    continue
                }
                guard !Task.isCancelled else { return }
                localVideoURLs[remote] = prepared
            }
        }
    }

    /// 끝에 가까워지면 서버의 다음 장을 먼저 받는다. 서버 목록을 끝까지 받은 뒤에만
    /// 다음 바퀴를 붙여, 안 본 쇼츠보다 본 쇼츠가 먼저 반복되지 않게 한다.
    @MainActor
    private func extendFeedIfNearEnd(at id: Int?) async {
        guard let id, !items.isEmpty, !feed.loadError,
              let index = pages.firstIndex(where: { $0.uid == id }) else { return }
        let currentItem = pages[index].item
        let serverIndex = feed.items.firstIndex(where: { $0.id == currentItem.id })

        // 회전된 화면 목록의 끝이 아니라 **서버에서 받은 최신 페이지의 끝**을 기준으로
        // 다음 장을 부른다. 그래야 눌렀던 위치보다 앞의 항목으로 감기기 전에 새 항목이 붙는다.
        if let serverIndex,
           serverIndex >= max(feed.items.count - 4, 0),
           feed.hasMore,
           !isExtendingFeed {
            isExtendingFeed = true
            let oldCount = feed.items.count
            await feed.loadMore()
            isExtendingFeed = false
            // 새 항목이 붙었으면 이제 끝이 아니므로 반복하지 않는다.
            if feed.items.count > oldCount { return }
        }

        // 로드 중이면 완료 후 목록 자체가 늘어난다. 서버에 더 있을 때는 반복 금지다.
        guard !feed.hasMore, index >= pages.count - 2 else { return }
        if !isExtendingFeed {
            cycles += 1
        }
    }

    private var topBar: some View {
        HStack {
            if let onBack {
                Button(action: onBack) {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(.black.opacity(0.55), in: Circle())
                        .overlay { Circle().stroke(.white.opacity(0.22), lineWidth: 1) }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("닫기")
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, playerSafeTopInset + 8)
    }

    /// 전체 화면 플레이어의 닫기 버튼을 기기별 상태 표시 영역 아래에 둔다.
    private var playerSafeTopInset: CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow?.safeAreaInsets.top }
            .first ?? 0
    }

    /// 화면을 먼저 바꾸고 서버에 보낸다. 실패하면 되돌린다.
    /// 목업 항목(서버에 없는 것)은 서버 호출 없이 화면 상태만 바꾼다.
    private func toggleLike(_ id: Int) {
        guard !savingLikeIDs.contains(id) else { return }
        savingLikeIDs.insert(id)
        let willLike = !likedIDs.contains(id)
        if willLike { likedIDs.insert(id) } else { likedIDs.remove(id) }

        guard feed.isLoaded else { savingLikeIDs.remove(id); return }
        Task {
            defer { savingLikeIDs.remove(id) }
            let ok = await ShortsAPI.setLiked(shortsID: id, liked: willLike)
            if ok { feed.setLiked(id, liked: willLike) } else { likeError = true }
            if !ok {
                await MainActor.run {
                    if willLike { likedIDs.remove(id) } else { likedIDs.insert(id) }
                }
            }
        }
    }
}

private struct ShortPageView: View {
    /// 쇼츠 판의 가로/세로 비(9:16). 올라온 영상 비율이 제각각이라 판을 고정하지 않으면
    /// 편마다 크기가 널뛴다 — 세로 영상은 화면을 꽉 채우고 가로 영상은 손바닥만 해진다.
    /// 판 안에서 비율이 남는 자리는 검은색이다 (안드로이드 `SHORTS_ASPECT_RATIO` 와 같은 값).
    static let playerAspectRatio: CGFloat = 9.0 / 16.0

    let item: ShortItem
    /// 전체 다운로드가 끝난 로컬 파일. nil 인 동안에는 재생기를 만들지 않는다.
    let localVideoURL: URL?
    let isActive: Bool
    let isLiked: Bool
    let isMuted: Bool
    let onLike: () -> Void
    let onToggleMute: () -> Void
    let onProfile: () -> Void
    let onVideoCall: () -> Void
    /// 차단 성공 후 부모가 피드를 새로 받게 한다 — 차단한 캐릭터가 화면에서 사라진다.
    let onBlocked: () -> Void
    /// 안 산 유료 편에서 "N 크레딧으로 보기"를 눌렀을 때.
    var onBuy: () -> Void = {}

    @State private var showsReport = false
    @State private var showsBlockConfirm = false
    /// 이 영상에 소리가 들어 있는가. 없으면 음소거 버튼이 할 일이 없다.
    @State private var hasAudio = true

    /// 상태바·다이내믹 아일랜드, 홈 인디케이터가 덮는 높이.
    ///
    /// 쇼츠 판은 화면을 통째로 쓰므로(ignoresSafeArea) 영상이 그 밑으로 들어간다.
    /// 세로가 짧은 영상은 어차피 위아래에 검은 여백이 생기니, 그만큼 안쪽으로
    /// 들이면 가려지는 부분 없이 다 보인다.
    private var safeTopInset: CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow?.safeAreaInsets.top }
            .first ?? 0
    }

    private var safeBottomInset: CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow?.safeAreaInsets.bottom }
            .first ?? 0
    }

    private var character: Character { item.character }

    /// 지금 보고 있는 카드인가. **탭으로 멈춘 것은 여기에 섞지 않는다.**
    ///
    /// 둘을 한 값으로 합치면 재생기가 탭 재개를 '새로 보러 온 것'으로 읽어 처음으로
    /// 되감는다. 화면을 벗어났다 돌아오면 처음부터, 탭으로 멈췄다 풀면 멈춘 자리에서
    /// 이어지도록 `isPlaying`·`isPaused` 를 따로 넘긴다.
    private var isPlaying: Bool {
        isActive
    }

    /// 틀 것이 있는가. 탭 일시정지·재생 표시와 플레이바가 이 값을 본다.
    ///
    /// **사진은 제외한다.** 사진 게시글도 videoURL 자리에 이미지 주소가 담겨 오므로
    /// 주소 유무만 보면 사진에서도 참이 됐다 — 가운데를 누르면 멈출 것도 없는데
    /// 일시정지 표시가 떴다.
    private var hasVideo: Bool {
        !item.isPhoto && item.videoURL != nil
    }

    /// 음소거할 소리가 아예 없는 판. 사진이거나, 오디오 트랙이 없는 영상이다.
    private var soundless: Bool {
        !hasVideo || !hasAudio
    }

    @State private var isPausedManually = false
    @State private var burstTrigger = 0
    /// 플레이바가 그릴 현재 시각·전체 길이.
    @State private var progress: (current: TimeInterval, duration: TimeInterval) = (0, 0)
    /// 재생기에 구간 이동을 거는 손잡이. 뷰가 다시 그려져도 같은 객체를 유지한다.
    @State private var seeker = PlayerSeeker()

    private func triggerLike() {
        let willLike = !isLiked
        onLike()
        guard willLike else { return }
        burstTrigger += 1
    }

    private func doubleTapLike() {
        if !isLiked { onLike() }
        burstTrigger += 1
    }

    var body: some View {
        ZStack {
            Color.black

            if item.paidOffer != nil {
                // 안 산 유료 편. 서버가 준 흐린 미리보기만 깐다(원본 주소는 오지 않는다).
                CachedAsyncImage(url: item.thumbnailURL) { image in
                    image.resizable().scaledToFit()
                } placeholder: {
                    Color.white.opacity(0.06)
                }
                .blur(radius: 6)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black)
                .aspectRatio(Self.playerAspectRatio, contentMode: .fit)
                .padding(.top, safeTopInset)
                .padding(.bottom, safeBottomInset)
                .clipped()
            } else if item.isPhoto, let photo = item.playbackURL {
                // 사진 게시글도 쇼츠로 나온다. 재생기에 넣으면 검은 화면만 뜨므로
                // 그림 한 장을 그린다. 세로가 아닌 사진도 잘리지 않게 전부 보여 준다.
                CachedAsyncImage(url: photo) { image in
                    image.resizable().scaledToFit()
                } placeholder: {
                    Color.white.opacity(0.06)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black)
                .aspectRatio(Self.playerAspectRatio, contentMode: .fit)
                .padding(.top, safeTopInset)
                .padding(.bottom, safeBottomInset)
                .clipped()
                .overlay {
                    LinearGradient(
                        colors: [.clear, .clear, .black.opacity(0.55)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            } else if let localVideoURL {
                // 전체 다운로드가 끝난 파일만 연다. 재생·중간 탐색 중에는 네트워크를 쓰지 않는다.
                RemoteVideoPlayerView(
                    videoURL: localVideoURL,
                    isPlaying: isPlaying,
                    isPaused: isPausedManually,
                    isMuted: isMuted,
                    // **어떤 비율이든 통째로 보여 준다.** 세로 영상만 꽉 채우던 동안에는
                    // 위아래가 잘렸고, 잘린 그 부분이 하필 상태바·다이내믹 아일랜드에
                    // 걸렸다. 기기마다 노치 모양이 달라 어디까지 가려질지도 장담할 수
                    // 없다. 검은 띠가 생기더라도 올린 그대로 다 보이는 쪽을 택한다.
                    videoGravity: .resizeAspect,
                    onProgress: { current, duration in progress = (current, duration) },
                    onAudioAvailability: { hasAudio = $0 },
                    seeker: seeker,
                    useStreamingCache: false,
                    adaptiveGravity: false
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black)
                .aspectRatio(Self.playerAspectRatio, contentMode: .fit)
                // 안전영역만큼 비워 둔다. 그 자리는 검은 배경(ZStack 의 Color.black)이
                // 채우므로, 영상이 상태바·홈 인디케이터 밑으로 들어가지 않는다.
                .padding(.top, safeTopInset)
                .padding(.bottom, safeBottomInset)
                .clipped()
                .overlay {
                    LinearGradient(
                        colors: [.clear, .clear, .black.opacity(0.55)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            } else if hasVideo {
                // 전체 파일을 받는 동안에는 목록에서 이미 본 썸네일을 그대로 보여 준다.
                // 영상 URL로 첫 프레임을 다시 뽑으면 전체 다운로드와 회선을 나눠 쓰므로,
                // 서버 썸네일(또는 번들 썸네일)만 사용한다.
                VideoThumbnailView(
                    resourceName: item.videoName,
                    remoteURL: nil,
                    thumbnailURL: item.thumbnailURL,
                    hue: item.hue,
                    contentMode: .fit,
                    usesBlackBackground: true
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black)
                .aspectRatio(Self.playerAspectRatio, contentMode: .fit)
                .padding(.top, safeTopInset)
                .padding(.bottom, safeBottomInset)
                .clipped()
                .overlay {
                    LinearGradient(
                        colors: [.clear, .clear, .black.opacity(0.55)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            } else {
                LinearGradient(
                    colors: [
                        Color(hue: item.hue, saturation: 0.55, brightness: 0.75),
                        Color(hue: item.hue + 0.06, saturation: 0.7, brightness: 0.35),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .aspectRatio(Self.playerAspectRatio, contentMode: .fit)
                .padding(.top, safeTopInset)
                .padding(.bottom, safeBottomInset)
                .overlay {
                    LinearGradient(
                        colors: [.clear, .clear, .black.opacity(0.55)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            }

            Color.clear
                .contentShape(Rectangle())
                .overlay {
                    PausedIndicator(
                        isPaused: isPausedManually && isActive && hasVideo,
                        size: 56
                    )
                }
                .onTapGesture(count: 2) {
                    doubleTapLike()
                }
                .onTapGesture(count: 1) {
                    guard isActive, hasVideo else { return }
                    isPausedManually.toggle()
                }

            if let offer = item.paidOffer {
                PaidLockOverlay(price: offer.price, onBuy: onBuy)
            }


            // 홈 인디케이터 위에 재생바를 두고, 그 위에 프로필을 얹는다.
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                    .allowsHitTesting(false)

                bottomControls

                if hasVideo, progress.duration > 0 {
                    VideoScrubBar(
                        current: progress.current,
                        duration: progress.duration,
                        onBegin: { seeker.beginScrub() },
                        onCommit: { seconds in
                            seeker.seek(to: seconds)
                            seeker.resumeAfterScrub()
                        }
                    )
                    .padding(.horizontal, 20)
                }
            }
            .padding(.bottom, overlayBottomInset)

            HeartBurstEffect(trigger: burstTrigger)
        }
        .clipped()
        .onChange(of: isActive) { _, active in
            if !active {
                isPausedManually = false
            }
        }
    }

    /// 오버레이(프로필·좋아요·재생바)를 띄울 높이.
    ///
    /// 영상 밑변을 따라가게 하면 편마다(세로·가로·정사각) 재생바 높이가 달라져서, 빠르게
    /// 넘기며 보는 화면에서 손가락이 매번 새 자리를 찾아야 한다. 자리는 고정이 낫다.
    private var overlayBottomInset: CGFloat {
        safeBottomInset + 12
    }

    private var bottomControls: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                Button(action: onProfile) {
                    HStack(spacing: 10) {
                        RemoteCharacterImage(character: character, url: item.photoURL, isCircle: true)
                            .frame(width: 40, height: 40)
                            .overlay {
                                Circle().stroke(.white.opacity(0.6), lineWidth: 1.5)
                            }

                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.characterName)
                                .font(.app(15, weight: .bold))
                                .foregroundStyle(.white)
                        }
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 20) {
                Button(action: triggerLike) {
                    Image(systemName: isLiked ? "heart.fill" : "heart")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(isLiked ? .pink : .white)
                        .symbolEffect(.bounce, value: isLiked)
                        .shadow(color: .black.opacity(0.3), radius: 5, y: 2)
                        .frame(width: 46, height: 46)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                // 소리가 없는 영상과 사진은 음소거할 것이 없다. 숨기지 않고 눕힌다 —
                // 버튼이 사라지면 줄이 흔들리고, 어디 갔나 찾게 된다.
                Button(action: onToggleMute) {
                    Image(systemName: soundless
                          ? "speaker.slash.fill"
                          : (isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill"))
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(soundless ? .white.opacity(0.35) : .white)
                        .shadow(color: .black.opacity(0.3), radius: 5, y: 2)
                        .frame(width: 46, height: 46)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(soundless)

                // 신고·차단. App Store 1.2 — 부적절 콘텐츠에 대한 조치 수단.
                Menu {
                    Button(role: .destructive) {
                        showsReport = true
                    } label: {
                        Label("신고하기", systemImage: "exclamationmark.bubble")
                    }
                    if item.characterID != nil {
                        Button(role: .destructive) {
                            showsBlockConfirm = true
                        } label: {
                            Label("이 캐릭터 차단", systemImage: "hand.raised")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.3), radius: 5, y: 2)
                        .frame(width: 46, height: 46)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 14)
        .sheet(isPresented: $showsReport) {
            ReportSheet(target: .shorts, targetID: item.id)
        }
        // alert 로 띄운다. confirmationDialog 는 iOS 26 에서 누른 자리에 붙는
        // 팝오버로 그려져 말꼬리가 엉뚱한 곳에 생기고 화면을 덮는다.
        .alert("\(item.characterName.withParticle("을", "를")) 차단할까요?", isPresented: $showsBlockConfirm) {
            Button("취소", role: .cancel) {}
            Button("차단하기", role: .destructive) {
                guard let characterID = item.characterID else { return }
                Task {
                    if await ModerationAPI.block(characterID: characterID) {
                        onBlocked()
                    }
                }
            }
        } message: {
            Text("차단하면 이 캐릭터의 콘텐츠가 더 이상 표시되지 않습니다. 설정 > 차단 목록에서 해제할 수 있습니다.")
        }
    }
}

#Preview {
    ShortsView(onProfile: { _ in }, onVideoCall: { _ in })
}

/// 목록과 플레이어에서 동일하게 표시하는 추가 페이지 상태. 실패 시 기존 항목은 유지한다.
private struct ShortsFeedStatus: View {
    @ObservedObject var store: ShortsStore

    var body: some View {
        if store.loading || store.loadError {
            HStack(spacing: 10) {
                if store.loading {
                    ProgressView().tint(.white)
                    Text(LocaleStore.text("쇼츠를 불러오는 중"))
                } else {
                    Text(LocaleStore.text("쇼츠를 불러오지 못했어요"))
                    Button("다시 시도") { Task { await store.retry() } }
                        .fontWeight(.bold)
                        .frame(minHeight: 44)
                }
            }
            .font(.system(size: 13))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, store.loading ? 14 : 2)
            .background(.black.opacity(0.85), in: Capsule())
            .accessibilityIdentifier("shorts-feed-status")
        }
    }
}

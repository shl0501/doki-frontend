import SwiftUI


/// 쇼츠 탭 첫 화면 — 칸이 모두 같은 3열 격자.
/// 한 칸을 누르면 그 항목부터 기존 전체화면 플레이어가 열린다.
struct ShortsView: View {
    let onProfile: (Character) -> Void
    let onVideoCall: (Character) -> Void

    @State private var playingItemID: Int?
    @StateObject private var store = ShortsStore()
    /// 격자를 몇 바퀴째 그리고 있는가. 바닥이 가까워지면 한 바퀴 더 붙인다.
    @State private var cycles = 1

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

    /// 칸 높이를 이만큼 줄인다. 원본 비율대로 두면 세로 영상이 길어 한 화면에 몇 개
    /// 안 들어오는데, 살짝만 낮춰도 아래가 훨씬 많이 보인다. 줄어든 만큼 위아래가
    /// 조금 잘리지만 얼굴은 대개 가운데라 티가 안 난다.
    private let heightScale: CGFloat = 0.82

    /// 이 칸의 가로/세로 비. 서버가 크기를 모르면 세로(9:16)로 본다 —
    /// 대부분이 세로라 틀려도 덜 튄다.
    private func ratio(_ item: ShortItem) -> CGFloat {
        guard let r = item.aspectRatio, r > 0 else { return 9.0 / 16.0 }
        // 너무 납작하거나 너무 긴 것이 한 열을 통째로 잡아먹지 않게 가둔다.
        return CGFloat(min(max(r, 0.45), 1.6))
    }

    /// 이 칸이 차지할 높이.
    private func cellHeight(_ item: ShortItem, width: CGFloat) -> CGFloat {
        (width / ratio(item) * heightScale).rounded()
    }

    /// 칸을 열별로 나눈다. **지금까지 가장 짧은 열**에 다음 칸을 넣어 아래를 고르게 맞춘다.
    ///
    /// 순서대로 3개씩 끊어 넣으면 긴 칸이 몰린 열만 길어져 아래가 크게 어긋난다.
    private func staggered(_ tiles: [LoopedTile], columnCount: Int, width: CGFloat) -> [[LoopedTile]] {
        var columns = Array(repeating: [LoopedTile](), count: max(columnCount, 1))
        var heights = Array(repeating: CGFloat.zero, count: columns.count)
        for tile in tiles {
            let shortest = heights.indices.min { heights[$0] < heights[$1] } ?? 0
            columns[shortest].append(tile)
            heights[shortest] += cellHeight(tile.item, width: width) + gap
        }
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
                // 칸 높이가 저마다 달라 격자로는 줄이 안 맞는다. 열을 직접 나눠
                // 제일 짧은 열에 다음 칸을 넣는 방식으로 쌓는다.
                HStack(alignment: .top, spacing: gap) {
                    ForEach(Array(columns.enumerated()), id: \.offset) { _, column in
                        LazyVStack(spacing: gap) {
                            ForEach(column) { entry in
                                tile(entry.item, width: cellW, height: cellHeight(entry.item, width: cellW))
                                    .onAppear {
                                        // 끝에서 여섯 칸 앞에 닿으면 다음 장을 받아 두고,
                                        // 서버에 더 없으면 같은 목록을 한 바퀴 더 붙인다 —
                                        // 그래서 스크롤이 바닥에 닿는 일이 없다.
                                        guard let idx = tiles.firstIndex(where: { $0.uid == entry.uid }),
                                              idx >= tiles.count - 6 else { return }
                                        Task { await store.loadMore() }
                                        if !items.isEmpty { cycles += 1 }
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
        .task { await store.load() }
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

    private func tile(_ item: ShortItem, width: CGFloat, height: CGFloat) -> some View {
        // 칸을 딱 붙여 깔기 때문에 둥근 모서리·테두리·그림자를 뺐다. 붙여 놓으면
        // 그것들이 칸 사이에 실금처럼 보여서, 없애야 그림이 이어져 보인다.
        Button {
            Track.shortsPlay(shortsID: item.id, characterID: item.characterID.map(String.init) ?? "")
            playingItemID = item.id
        } label: {
            Color.clear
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
                            hue: item.hue
                        )
                    }
                }
                .overlay(alignment: .topTrailing) { mediaBadge(item) }
                .clipped()
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableTileStyle())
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
    static let limit = 3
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
    @State private var activeItemID: Int?
    @State private var isMuted = false
    /// 미리 받기 예약. 카드가 바뀌면 취소하고 다시 건다(빠르게 넘길 때 안 받게).
    @State private var prefetchTask: Task<Void, Never>?
    /// 미리 받아 둘 앞부분 크기. 색인 + 초반 2초 남짓이면 즉시 재생이 시작된다.
    private static let headBytes = 1_200_000

    private var feed: ShortsStore { store ?? ownStore }

    /// 재생기에 보여 줄 목록. **누른 편부터 아래로만** 담는다.
    ///
    /// 목록에서 5번째를 눌렀는데 위로 스와이프해서 1~4번으로 거슬러 올라갈 수 있으면
    /// "지금부터 이어서 본다"는 흐름이 깨진다. 재생은 한 방향으로만 흐르고, 되돌아가는
    /// 것은 **이미 지나온 편까지만** 허용한다.
    private var items: [ShortItem] {
        let all = feed.items
        guard let startItemID, let start = all.firstIndex(where: { $0.id == startItemID })
        else { return all }
        return Array(all[start...])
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
                                isActive: activeItemID == page.uid,
                                isLiked: likedIDs.contains(page.item.id),
                                isMuted: isMuted,
                                onLike: { toggleLike(page.item.id) },
                                onToggleMute: { isMuted.toggle() },
                                onProfile: { onProfile(page.item.character) },
                                onVideoCall: { onVideoCall(page.item.character) },
                                onBlocked: {
                                    // 서버 목록이 이미 걸러 주므로 새로 받기만 하면 사라진다.
                                    Task { await feed.load() }
                                }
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
            // 목록에서 누른 항목이 없거나(설정에서 바로 들어옴) 서버 목록에 없으면 첫 편부터.
            // 첫 바퀴의 uid 는 item.id 와 같다.
            let wanted = startItemID.flatMap { id in items.first { $0.id == id }?.id }
            activeItemID = wanted ?? pages.first?.uid
            prefetchAhead(of: activeItemID)
        }
        .onChange(of: activeItemID) { _, id in
            extendLoopIfNearEnd(at: id)
            prefetchAhead(of: id)
            countForGuest(id)
        }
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

                Text("게스트는 \(GuestShortsGate.limit)편까지 펼쳐 볼 수 있어요.\n로그인하면 전부 이어서 볼 수 있어요.")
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

    /// 다음 몇 편을 미리 받아 둔다. 넘기는 순간 이미 로컬에 있으면 기다림 없이 시작한다.
    ///
    /// **손이 멈춘 뒤에 시작한다.** 쭉쭉 넘기는 동안 매번 받기 시작하면 지나쳐 버린
    /// 영상까지 계속 받게 되고(받던 것을 중간에 끊을 수단이 없다), 그만큼 회선을
    /// 나눠 써서 정작 지금 보고 있는 영상이 늦어진다. 0.4초 쉬었다가 시작하면
    /// 빠르게 지나간 편들은 아예 요청되지 않는다.
    ///
    /// 지금 보는 편은 재생기가 이미 받고 있으므로 대상이 아니다. `prefetchOrdered` 는
    /// 앞에서부터 하나씩 끝내고 다음으로 넘어가므로 한 번에 한 편만 받는다.
    private func prefetchAhead(of id: Int?) {
        // 보고 있는 편과 다음 편을 **디스크에 남긴다.**
        //
        // AVPlayer 의 버퍼는 메모리라 재생이 끝나면 버려진다. 그래서 한 번 본 영상도
        // 되돌아오면 다시 받아야 하고, 중간으로 건너뛰면 그 구간을 또 받는다.
        // 파일로 갖고 있으면 두 번째부터는 네트워크를 아예 안 쓴다
        // (`CallMediaCache.playbackURL` 이 로컬 파일을 돌려준다).
        //
        // **1.5초 늦춰 시작한다.** 재생기가 초반 버퍼를 채우는 동안 같은 파일을 또
        // 받으면 회선을 나눠 써서 지금 보는 영상이 먼저 끊긴다. 쭉쭉 넘길 때
        // 지나친 편이 받아지지 않는 효과도 겸한다.
        prefetchTask?.cancel()
        guard let id, let index = pages.firstIndex(where: { $0.uid == id }) else { return }
        prefetchTask = Task {
            // **지금 보는 영상이 먼저다.** 2초 기다렸다가 다음 편을 받는다.
            //
            // 누르자마자 다음 편들까지 받기 시작하면 회선을 나눠 써서 정작 사용자가
            // 누른 영상이 늦게 뜬다. 쭉쭉 넘기는 동안 아무것도 안 받는 효과도 겸한다.
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            // 앞부분만 받으므로 편당 1.2MB. 넉넉히 앞을 대비한다.
            // 지금 보는 영상이 우선이다. 앞은 2편이면 충분하다.
            let depth = NetworkQuality.shared.level == .high ? 2 : 1
            for url in pages.dropFirst(index + 1).prefix(depth).compactMap(\.item.playbackURL) {
                // 앞부분(1.2MB)만 받는다. 통째로 받으면 다음 편 전체가 지금 보는
                // 영상과 회선을 나눠 쓴다 — 예전에 이걸로 재생이 끊겼다.
                StreamingCache.shared.prefetchHead(url)
            }
        }
    }

    /// 끝에서 두 편 안으로 들어오면 다음 바퀴를 뒤에 붙인다. 그래서 스크롤이
    /// 바닥에 닿는 일이 없다 — 마지막 편 다음은 언제나 첫 편이다.
    private func extendLoopIfNearEnd(at id: Int?) {
        guard let id, !items.isEmpty,
              let index = pages.firstIndex(where: { $0.uid == id }) else { return }
        if index >= pages.count - 2 {
            cycles += 1
        }
    }

    private var topBar: some View {
        ZStack {
            HStack {
                if let onBack {
                    Button(action: onBack) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 38, height: 38)
                            .background(.black.opacity(0.35), in: Circle())
                            .overlay { Circle().stroke(.white.opacity(0.2), lineWidth: 1) }
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 56)
    }

    /// 화면을 먼저 바꾸고 서버에 보낸다. 실패하면 되돌린다.
    /// 목업 항목(서버에 없는 것)은 서버 호출 없이 화면 상태만 바꾼다.
    private func toggleLike(_ id: Int) {
        let willLike = !likedIDs.contains(id)
        if willLike { likedIDs.insert(id) } else { likedIDs.remove(id) }

        guard feed.isLoaded else { return }
        Task {
            let ok = await ShortsAPI.setLiked(shortsID: id, liked: willLike)
            if !ok {
                await MainActor.run {
                    if willLike { likedIDs.remove(id) } else { likedIDs.insert(id) }
                }
            }
        }
    }
}

private struct ShortPageView: View {
    let item: ShortItem
    let isActive: Bool
    let isLiked: Bool
    let isMuted: Bool
    let onLike: () -> Void
    let onToggleMute: () -> Void
    let onProfile: () -> Void
    let onVideoCall: () -> Void
    /// 차단 성공 후 부모가 피드를 새로 받게 한다 — 차단한 캐릭터가 화면에서 사라진다.
    let onBlocked: () -> Void

    @State private var showsReport = false
    @State private var showsBlockConfirm = false

    private var character: Character { item.character }

    /// 지금 보고 있는 카드인가. **탭으로 멈춘 것은 여기에 섞지 않는다.**
    ///
    /// 둘을 한 값으로 합치면 재생기가 탭 재개를 '새로 보러 온 것'으로 읽어 처음으로
    /// 되감는다. 화면을 벗어났다 돌아오면 처음부터, 탭으로 멈췄다 풀면 멈춘 자리에서
    /// 이어지도록 `isPlaying`·`isPaused` 를 따로 넘긴다.
    private var isPlaying: Bool {
        isActive
    }

    /// 번들 영상이든 서버 영상이든 틀 것이 있는가. 탭 일시정지·재생 표시가 이 값을 본다.
    private var hasVideo: Bool {
        item.videoURL != nil
    }

    @State private var isPausedManually = false
    /// 사진을 펼쳐 보는 중. 확대·이동은 그 화면 안에서만 한다.
    @State private var photoOpened = false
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

            if item.isPhoto, let photo = item.playbackURL {
                // 사진 게시글도 쇼츠로 나온다. 재생기에 넣으면 검은 화면만 뜨므로
                // 그림 한 장을 그린다. 세로가 아닌 사진도 잘리지 않게 전부 보여 준다.
                CachedAsyncImage(url: photo) { image in
                    image.resizable().scaledToFit()
                } placeholder: {
                    Color.white.opacity(0.06)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .overlay {
                    LinearGradient(
                        colors: [.clear, .clear, .black.opacity(0.55)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            } else if let videoURL = item.playbackURL {
                // 서버에서 온 항목. 번들에 파일이 없으므로 원격 재생기를 쓴다.
                RemoteVideoPlayerView(
                    videoURL: videoURL,
                    isPlaying: isPlaying,
                    isPaused: isPausedManually,
                    isMuted: isMuted,
                    onProgress: { current, duration in progress = (current, duration) },
                    seeker: seeker,
                    useStreamingCache: true,
                    // 세로가 아닌 영상(정사각·가로)은 꽉 채우면 얼굴까지 잘려 나간다.
                    // 그런 것만 통째로 보여 준다 — 위아래 여백이 생겨도 그게 낫다.
                    adaptiveGravity: true
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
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

            // 사진에는 재생바도 일시정지도 없다. 그래서 아무 표시가 없으면 "영상인데
            // 안 돌아간다"로 읽힌다. 사진이라고 말해 주고, 그 자리에서 펼쳐 볼 수 있게 한다.
            if item.isPhoto {
                VStack {
                    HStack {
                        Spacer()
                        photoOpenButton
                    }
                    Spacer()
                }
                .padding(.top, 56)
                .padding(.trailing, 12)
            }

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
                    .padding(.horizontal, 12)
                    .padding(.bottom, 4)
                }
            }

            HeartBurstEffect(trigger: burstTrigger)
        }
        .clipped()
        .onChange(of: isActive) { _, active in
            if !active {
                isPausedManually = false
                photoOpened = false
            }
        }
        .fullScreenCover(isPresented: $photoOpened) {
            if let photo = item.playbackURL {
                PhotoZoomView(url: photo) { photoOpened = false }
            }
        }
    }

    /// 사진을 펼쳐 보는 단추.
    ///
    /// 쇼츠 칸은 세로로 길어서, 가로 사진이 들어오면 위아래 검은 여백이 화면의 절반을
    /// 차지한다. 꽉 채워 잘라 버리면 얼굴이 잘리므로 그럴 수도 없다. 대신 원할 때
    /// 크게 볼 길을 준다 — 확대와 이동은 그 화면 안에서만 되니 위아래 넘기기와 싸우지
    /// 않는다.
    private var photoOpenButton: some View {
        Button { photoOpened = true } label: {
            HStack(spacing: 5) {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 11, weight: .bold))
                Text("사진 펴기")
                    .font(.app(12, weight: .semibold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 11)
            .frame(height: 30)
            .background(.black.opacity(0.38), in: Capsule())
            .overlay { Capsule().stroke(.white.opacity(0.25), lineWidth: 1) }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("shorts-photo-expand")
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

                Button(action: onToggleMute) {
                    Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.3), radius: 5, y: 2)
                        .frame(width: 46, height: 46)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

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
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
        .sheet(isPresented: $showsReport) {
            ReportSheet(target: .shorts, targetID: item.id)
        }
        .confirmationDialog(
            "\(item.characterName.withParticle("을", "를")) 차단할까요?",
            isPresented: $showsBlockConfirm,
            titleVisibility: .visible
        ) {
            Button("차단하기", role: .destructive) {
                guard let characterID = item.characterID else { return }
                Task {
                    if await ModerationAPI.block(characterID: characterID) {
                        onBlocked()
                    }
                }
            }
            Button("취소", role: .cancel) {}
        } message: {
            Text("차단하면 이 캐릭터의 콘텐츠가 더 이상 표시되지 않습니다. 설정 > 차단 목록에서 해제할 수 있습니다.")
        }
    }
}

#Preview {
    ShortsView(onProfile: { _ in }, onVideoCall: { _ in })
}

/// 사진 한 장을 크게 펼쳐 보는 화면.
///
/// 확대는 손가락으로 하고, 확대한 뒤에만 끌어서 옮길 수 있다. 원래 크기일 때 끌기를
/// 열어 두면 사진이 화면 밖으로 흘러 나가 되돌릴 방법이 없어진다.
private struct PhotoZoomView: View {
    let url: URL
    let onClose: () -> Void

    @State private var scale: CGFloat = 1
    /// 손을 떼기 전까지의 배율. 뗄 때 이 값을 `scale` 에 합친다.
    @State private var pinch: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var dragStart: CGSize = .zero

    private static let maxScale: CGFloat = 4

    private var current: CGFloat { min(max(scale * pinch, 1), Self.maxScale) }
    private var isZoomed: Bool { current > 1.01 }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            CachedAsyncImage(url: url) { image in
                image.resizable().scaledToFit()
            } placeholder: {
                ProgressView().tint(.white)
            }
            .scaleEffect(current)
            .offset(offset)
            .gesture(
                MagnifyGesture()
                    .onChanged { pinch = $0.magnification }
                    .onEnded { _ in
                        scale = current
                        pinch = 1
                        // 원래 크기로 돌아오면 위치도 같이 돌린다. 안 그러면 화면 밖으로
                        // 밀려난 채 제자리인 사진이 남는다.
                        if !isZoomed {
                            withAnimation(.spring(response: 0.3)) { offset = .zero }
                        }
                    }
            )
            .simultaneousGesture(
                DragGesture()
                    .onChanged { value in
                        guard isZoomed else { return }
                        offset = CGSize(
                            width: dragStart.width + value.translation.width,
                            height: dragStart.height + value.translation.height
                        )
                    }
                    .onEnded { _ in dragStart = offset }
            )
            .onTapGesture(count: 2) {
                withAnimation(.spring(response: 0.3)) {
                    if isZoomed {
                        scale = 1
                        offset = .zero
                        dragStart = .zero
                    } else {
                        scale = 2.5
                    }
                }
            }

            VStack {
                HStack {
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .background(.black.opacity(0.45), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("닫기")
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)

                Spacer()

                // 처음 열면 무엇을 할 수 있는지 모른다. 확대하기 전까지만 알려 준다.
                if !isZoomed {
                    Text("두 번 누르거나 손가락으로 벌려서 확대")
                        .font(.app(12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.55))
                        .padding(.bottom, 28)
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.2), value: isZoomed)
        }
        .statusBarHidden()
    }
}

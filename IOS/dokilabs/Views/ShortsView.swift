import SwiftUI


/// 쇼츠 탭 첫 화면 — 크기가 섞인 모자이크 썸네일.
/// 한 칸을 누르면 그 항목부터 기존 전체화면 플레이어가 열린다.
///
/// 균일한 3열 격자는 칸이 전부 같아 눈이 머물 곳이 없다.
/// 세 칸마다 한 칸을 2×2로 키우고 그 자리를 좌/우로 번갈아 두면
/// 스크롤하는 내내 큰 칸이 지그재그로 지나가며 리듬이 생긴다.
struct ShortsView: View {
    let onProfile: (Character) -> Void
    let onVideoCall: (Character) -> Void

    @State private var playingItemID: Int?
    @StateObject private var store = ShortsStore()

    private var items: [ShortItem] { store.items }
    private let gap: CGFloat = 6
    private let sideInset: CGFloat = 12

    var body: some View {
        GeometryReader { geo in
            // 3열 기준 한 칸 크기. 큰 칸은 여기에 여백을 더해 정확히 2칸을 덮는다.
            let cellW = (geo.size.width - sideInset * 2 - gap * 2) / 3
            let cellH = cellW * 16 / 9

            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: gap) {
                    ForEach(rows) { row in
                        rowView(row, cellW: cellW, cellH: cellH)
                    }
                }
                .padding(.horizontal, sideInset)
                .padding(.vertical, gap)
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

    /// 항목을 셋씩 묶고, 묶음마다 배치를 돌려 쓴다.
    /// 큰 칸 → 균일 → 큰 칸(반대쪽) → 균일 순서라 같은 모양이 붙어 나오지 않는다.
    ///
    /// 큰 칸의 개수와 위치는 이 패턴이 정하고, 그 자리를 누가 차지할지는 중요도가 정한다.
    /// 크기를 중요도에 통째로 맡기면 3열에 2×2가 두 개 겹치는 순간 빈칸이 생긴다.
    private var rows: [MosaicRow] {
        let pattern: [MosaicRow.Style] = [.featuredLeft, .triple, .featuredRight, .triple]
        var result: [MosaicRow] = []
        var index = 0

        while index < items.count {
            let slice = Array(items[index ..< min(index + 3, items.count)])
            // 세 칸이 다 차지 않은 마지막 묶음은 큰 칸을 만들 수 없다.
            let style = slice.count == 3 ? pattern[result.count % pattern.count] : .triple

            let arranged: [ShortItem] = switch style {
            case .featuredLeft: promoting(slice, toSlot: 0)
            case .featuredRight: promoting(slice, toSlot: 2)
            case .triple: slice
            }

            result.append(MosaicRow(id: result.count, style: style, items: arranged))
            index += 3
        }
        return result
    }

    /// 점수가 가장 높은 항목을 큰 칸 자리로 옮긴다. 나머지는 원래 순서를 지킨다.
    /// 묶음 안에서 자리만 바꾸는 것이라 줄 구조와 전체 순서 흐름은 그대로다.
    private func promoting(_ slice: [ShortItem], toSlot slot: Int) -> [ShortItem] {
        guard let best = slice.max(by: { weight($0) < weight($1) }),
              let from = slice.firstIndex(where: { $0.id == best.id }),
              from != slot
        else { return slice }

        var moved = slice
        moved.remove(at: from)
        moved.insert(best, at: slot)
        return moved
    }

    /// 큰 칸을 누구에게 줄지 정하는 중요도. 지금은 목업 반응 수를 임시로 쓴다.
    /// 서버 피드가 붙으면 응답이 내려주는 랭킹 점수로 갈아끼우면 된다.
    /// 댓글은 좋아요보다 품이 드는 반응이라 가중치를 더 준다.
    private func weight(_ item: ShortItem) -> Int {
        item.likes + item.comments * 3
    }

    @ViewBuilder
    private func rowView(_ row: MosaicRow, cellW: CGFloat, cellH: CGFloat) -> some View {
        let bigW = cellW * 2 + gap
        let bigH = cellH * 2 + gap

        switch row.style {
        case .triple:
            HStack(spacing: gap) {
                ForEach(row.items) { item in
                    tile(item, width: cellW, height: cellH)
                }
            }

        case .featuredLeft:
            HStack(spacing: gap) {
                tile(row.items[0], width: bigW, height: bigH, isFeatured: true)
                VStack(spacing: gap) {
                    tile(row.items[1], width: cellW, height: cellH)
                    tile(row.items[2], width: cellW, height: cellH)
                }
            }

        case .featuredRight:
            HStack(spacing: gap) {
                VStack(spacing: gap) {
                    tile(row.items[0], width: cellW, height: cellH)
                    tile(row.items[1], width: cellW, height: cellH)
                }
                tile(row.items[2], width: bigW, height: bigH, isFeatured: true)
            }
        }
    }

    private func tile(_ item: ShortItem, width: CGFloat, height: CGFloat, isFeatured: Bool = false) -> some View {
        // 큰 칸은 반경도 같이 키워야 작은 칸과 곡률이 비슷해 보인다.
        let shape = RoundedRectangle(cornerRadius: isFeatured ? 20 : 14, style: .continuous)

        return Button { playingItemID = item.id } label: {
            Color.clear
                .frame(width: width, height: height)
                .overlay {
                    VideoThumbnailView(
                        resourceName: item.videoName,
                        remoteURL: item.videoURL,
                        hue: item.hue
                    )
                }
                .clipShape(shape)
                .overlay {
                    // 어두운 배경 위에서 카드 경계가 사라지지 않게 하는 아주 옅은 테두리.
                    shape.stroke(.white.opacity(0.09), lineWidth: 0.5)
                }
                .shadow(color: .black.opacity(0.5), radius: 12, y: 6)
                .contentShape(shape)
        }
        .buttonStyle(PressableTileStyle())
    }
}

/// 모자이크 한 줄. 세 항목이 배치 방식 하나를 공유한다.
private struct MosaicRow: Identifiable {
    enum Style {
        case triple
        case featuredLeft
        case featuredRight
    }

    let id: Int
    let style: Style
    let items: [ShortItem]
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

struct ShortsPlayerView: View {

    let onProfile: (Character) -> Void
    let onVideoCall: (Character) -> Void
    var onBack: (() -> Void)? = nil
    var startItemID: Int? = nil
    /// 목록 화면에서 넘겨받은 저장소. 단독으로 열릴 때(설정 → 쇼츠)는 스스로 만든다.
    var store: ShortsStore? = nil

    @StateObject private var ownStore = ShortsStore()
    @State private var likedIDs: Set<Int> = []
    @State private var activeItemID: Int?
    @State private var isMuted = false

    private var feed: ShortsStore { store ?? ownStore }
    private var items: [ShortItem] { feed.items }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        ForEach(items) { item in
                            ShortPageView(
                                item: item,
                                isActive: activeItemID == item.id,
                                isLiked: likedIDs.contains(item.id),
                                isMuted: isMuted,
                                onLike: { toggleLike(item.id) },
                                onToggleMute: { isMuted.toggle() },
                                onProfile: { onProfile(item.character) },
                                onVideoCall: { onVideoCall(item.character) }
                            )
                            .id(item.id)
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
            }
        }
        .background(.black)
        .clipped()
        .ignoresSafeArea()
        .task {
            await feed.load()
            // 목록에서 누른 항목이 없거나(설정에서 바로 들어옴) 서버 목록에 없으면 첫 편부터.
            let wanted = startItemID.flatMap { id in items.first { $0.id == id }?.id }
            activeItemID = wanted ?? items.first?.id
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

    private var character: Character { item.character }

    private var isPlaying: Bool {
        isActive && !isPausedManually
    }

    /// 번들 영상이든 서버 영상이든 틀 것이 있는가. 탭 일시정지·재생 표시가 이 값을 본다.
    private var hasVideo: Bool {
        item.videoURL != nil || item.videoName != nil
    }

    @State private var isPausedManually = false
    @State private var burstTrigger = 0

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

            if let videoURL = item.videoURL {
                // 서버에서 온 항목. 번들에 파일이 없으므로 원격 재생기를 쓴다.
                RemoteVideoPlayerView(
                    videoURL: videoURL,
                    isPlaying: isPlaying,
                    isMuted: isMuted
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
            } else if let videoName = item.videoName {
                LoopingVideoPlayerView(
                    resourceName: videoName,
                    isPlaying: isPlaying,
                    isMuted: isMuted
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
                    if isPausedManually, isActive, hasVideo {
                        Image(systemName: "play.fill")
                            .font(.system(size: 56, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.9))
                            .shadow(color: .black.opacity(0.35), radius: 8, y: 2)
                            .allowsHitTesting(false)
                    }
                }
                .onTapGesture(count: 2) {
                    doubleTapLike()
                }
                .onTapGesture(count: 1) {
                    guard isActive, hasVideo else { return }
                    isPausedManually.toggle()
                }

            VStack(spacing: 0) {
                Spacer(minLength: 0)
                    .allowsHitTesting(false)

                bottomControls
            }

            HeartBurstEffect(trigger: burstTrigger)
        }
        .clipped()
        .onChange(of: isActive) { _, active in
            if !active {
                isPausedManually = false
            }
        }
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
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
    }
}

#Preview {
    ShortsView(onProfile: { _ in }, onVideoCall: { _ in })
}

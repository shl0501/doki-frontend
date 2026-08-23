import SwiftUI


/// 쇼츠 탭 첫 화면 — 칸이 모두 같은 3열 격자.
/// 한 칸을 누르면 그 항목부터 기존 전체화면 플레이어가 열린다.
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
            let cellW = (geo.size.width - sideInset * 2 - gap * 2) / 3
            let cellH = cellW * 16 / 9
            let columns = Array(repeating: GridItem(.fixed(cellW), spacing: gap), count: 3)

            ScrollView(showsIndicators: false) {
                LazyVGrid(columns: columns, spacing: gap) {
                    ForEach(items) { item in
                        tile(item, width: cellW, height: cellH)
                            .onAppear {
                                // 끝에서 여섯 칸(두 줄) 앞에 닿으면 다음 장을 받아 둔다.
                                // 바닥에 닿고 나서 받으면 스크롤이 한 번 멈춘다.
                                guard let idx = items.firstIndex(where: { $0.id == item.id }),
                                      idx >= items.count - 6 else { return }
                                Task { await store.loadMore() }
                            }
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

    private func tile(_ item: ShortItem, width: CGFloat, height: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)

        return Button {
            Track.shortsPlay(shortsID: item.id, characterID: item.characterID.map(String.init) ?? "")
            playingItemID = item.id
        } label: {
            Color.clear
                .frame(width: width, height: height)
                .overlay {
                    VideoThumbnailView(
                        resourceName: nil,
                        // 썸네일이 있으면 영상 주소를 넘기지 않는다. 넘기면 썸네일을
                        // 못 받았을 때 영상을 열어 첫 프레임을 뽑는데, 목록 화면에서
                        // 그러면 영상 여러 개가 동시에 열려 정작 누른 영상이 밀린다.
                        remoteURL: item.thumbnailURL == nil ? item.videoURL : nil,
                        thumbnailURL: item.thumbnailURL,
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
            prefetchAhead(of: activeItemID)
        }
        .onChange(of: activeItemID) { _, id in
            prefetchAhead(of: id)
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
        guard let id, let index = items.firstIndex(where: { $0.id == id }) else { return }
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
            for url in items.dropFirst(index + 1).prefix(depth).compactMap(\.playbackURL) {
                // 앞부분(1.2MB)만 받는다. 통째로 받으면 다음 편 전체가 지금 보는
                // 영상과 회선을 나눠 쓴다 — 예전에 이걸로 재생이 끊겼다.
                StreamingCache.shared.prefetchHead(url)
            }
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

            if let videoURL = item.playbackURL {
                // 서버에서 온 항목. 번들에 파일이 없으므로 원격 재생기를 쓴다.
                RemoteVideoPlayerView(
                    videoURL: videoURL,
                    isPlaying: isPlaying,
                    isPaused: isPausedManually,
                    isMuted: isMuted,
                    onProgress: { current, duration in progress = (current, duration) },
                    seeker: seeker,
                    useStreamingCache: true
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

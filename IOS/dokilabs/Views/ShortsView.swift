import SwiftUI


/// 쇼츠 탭 첫 화면 — 인스타 릴스처럼 썸네일 격자.
/// 한 칸을 누르면 그 항목부터 기존 전체화면 플레이어가 열린다.
struct ShortsView: View {
    let onProfile: (Character) -> Void
    let onVideoCall: (Character) -> Void

    @State private var playingItemID: Int?

    private let items = SampleData.shortItems
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 3)

    var body: some View {
        // 탭 바에 이미 '숏츠'라고 적혀 있어 화면 안 제목은 자리만 먹는다.
        // 제목을 빼고 그리드가 화면을 꽉 쓰게 둔다.
        ScrollView {
            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(items) { item in
                    Button { playingItemID = item.id } label: {
                        cell(item)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 2)
        }
        .background(.black)
        .fullScreenCover(item: Binding(
            get: { playingItemID.map(ShortsStart.init(id:)) },
            set: { playingItemID = $0?.id }
        )) { start in
            ShortsPlayerView(
                onProfile: onProfile,
                onVideoCall: onVideoCall,
                onBack: { playingItemID = nil },
                startItemID: start.id
            )
        }
    }

    private func cell(_ item: ShortItem) -> some View {
        Color.clear
            .aspectRatio(9 / 16, contentMode: .fit)
            .overlay {
                VideoThumbnailView(resourceName: item.videoName, hue: item.hue)
            }
            .clipped()
            .contentShape(Rectangle())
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

    @State private var likedIDs: Set<Int> = []
    @State private var activeItemID: Int?
    @State private var isMuted = false

    private var items: [ShortItem] { SampleData.shortItems }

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
                                onProfile: {
                                    onProfile(SampleData.character(named: item.characterName))
                                },
                                onVideoCall: {
                                    onVideoCall(SampleData.character(named: item.characterName))
                                }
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
        .onAppear {
            activeItemID = startItemID ?? items.first?.id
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

    private func toggleLike(_ id: Int) {
        if likedIDs.contains(id) {
            likedIDs.remove(id)
        } else {
            likedIDs.insert(id)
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

    private var character: Character {
        SampleData.character(named: item.characterName)
    }

    private var isPlaying: Bool {
        isActive && !isPausedManually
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

            if let videoName = item.videoName {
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
                    if isPausedManually, isActive, item.videoName != nil {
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
                    guard isActive, item.videoName != nil else { return }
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
                        CharacterArtwork(character: character, isCircle: true)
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

                Button(action: onVideoCall) {
                    VStack(spacing: 6) {
                        Image(systemName: "video.fill")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 54, height: 54)
                            .background(AppTheme.callButtonGradient, in: Circle())
                            .overlay { Circle().stroke(.white.opacity(0.3), lineWidth: 1) }
                            .shadow(color: AppTheme.callGreen.opacity(0.45), radius: 10, y: 4)
                        Text("통화")
                            .font(.app(11, weight: .semibold))
                            .foregroundStyle(.white)
                    }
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

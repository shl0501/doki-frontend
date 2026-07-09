import SwiftUI

struct ShortsView: View {
    let onProfile: (Character) -> Void
    let onVideoCall: (Character) -> Void
    var onBack: (() -> Void)? = nil
    var startItemID: Int? = nil

    @State private var likedIDs: Set<Int> = []
    @State private var activeItemID: Int?
    @State private var isMuted = false
    @State private var filter: ShortsFilter = .all

    enum ShortsFilter: String, CaseIterable {
        case all = "전체"
        case liked = "팔로잉"
    }

    private var items: [ShortItem] {
        switch filter {
        case .all:
            return SampleData.shortItems
        case .liked:
            return SampleData.shortItems.filter {
                SampleData.likedCharacterNames.contains($0.characterName)
            }
        }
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
        .ignoresSafeArea(edges: .top)
        .onAppear {
            activeItemID = startItemID ?? items.first?.id
        }
        .onChange(of: filter) { _, _ in
            activeItemID = items.first?.id
        }
    }

    private var topBar: some View {
        ZStack {
            if onBack == nil {
                filterPicker
            }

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

    private var filterPicker: some View {
        HStack(spacing: 4) {
            ForEach(ShortsFilter.allCases, id: \.self) { item in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { filter = item }
                } label: {
                    Text(item.rawValue)
                        .font(.app(13, weight: .semibold))
                        .foregroundStyle(filter == item ? .white : .white.opacity(0.6))
                        .padding(.horizontal, 14)
                        .frame(height: 32)
                        .background(
                            filter == item ? Color.white.opacity(0.25) : Color.clear,
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(.black.opacity(0.35), in: Capsule())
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

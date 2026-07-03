import SwiftUI

struct ShortsView: View {
    let onProfile: (Character) -> Void
    let onVideoCall: (Character) -> Void

    @State private var likedIDs: Set<Int> = []
    @State private var activeItemID: Int?
    @State private var isMuted = false

    var body: some View {
        GeometryReader { geo in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 0) {
                    ForEach(SampleData.shortItems) { item in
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
        }
        .background(.black)
        .clipped()
        .onAppear {
            activeItemID = SampleData.shortItems.first?.id
        }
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

    private var displayLikes: Int {
        isLiked ? item.likes + 1 : item.likes
    }

    private var isPlaying: Bool {
        isActive && !isPausedManually
    }

    @State private var isPausedManually = false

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

            if item.videoName != nil {
                Color.clear
                    .contentShape(Rectangle())
                    .overlay {
                        if isPausedManually, isActive {
                            Image(systemName: "play.fill")
                                .font(.system(size: 56, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.9))
                                .shadow(color: .black.opacity(0.35), radius: 8, y: 2)
                                .allowsHitTesting(false)
                        }
                    }
                    .onTapGesture {
                        guard isActive else { return }
                        isPausedManually.toggle()
                    }
            }

            VStack(spacing: 0) {
                HStack {
                    Text("숏츠")
                        .font(.app(18, weight: .bold))
                        .foregroundStyle(.white)
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .allowsHitTesting(false)

                Spacer(minLength: 0)
                    .allowsHitTesting(false)

                bottomControls
            }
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
                            Text("@\(item.handle)")
                                .font(.app(12))
                                .foregroundStyle(.white.opacity(0.75))
                        }
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Text(item.caption)
                    .font(.app(14))
                    .foregroundStyle(.white)
                    .lineLimit(3)
                    .lineSpacing(3)
                    .allowsHitTesting(false)

                HStack(spacing: 6) {
                    Image(systemName: "music.note")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.85))
                    Text(item.sound)
                        .font(.app(12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(1)
                }
                .allowsHitTesting(false)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 22) {
                actionButton(
                    icon: "video.fill",
                    label: "통화",
                    tint: AppTheme.callGreen,
                    action: onVideoCall
                )
                actionButton(
                    icon: isLiked ? "heart.fill" : "heart",
                    label: formatCount(displayLikes),
                    tint: isLiked ? .pink : .white,
                    action: onLike
                )
                actionButton(
                    icon: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                    label: isMuted ? "음소거" : "소리",
                    tint: .white,
                    action: onToggleMute
                )
                actionButton(icon: "paperplane.fill", label: "공유", tint: .white, action: {})
                Button(action: onProfile) {
                    CharacterArtwork(character: character, isCircle: true)
                        .frame(width: 44, height: 44)
                        .overlay {
                            Circle().stroke(.white, lineWidth: 2)
                        }
                        .padding(8)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
    }

    private func actionButton(icon: String, label: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(tint)
                Text(label)
                    .font(.app(11, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .padding(8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func formatCount(_ value: Int) -> String {
        if value >= 10_000 {
            let formatted = Double(value) / 10_000
            return String(format: "%.1f만", formatted)
        }
        if value >= 1_000 {
            return "\(value / 1_000)천"
        }
        return "\(value)"
    }
}

#Preview {
    ShortsView(onProfile: { _ in }, onVideoCall: { _ in })
}

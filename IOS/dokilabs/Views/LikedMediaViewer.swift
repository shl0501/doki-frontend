import SwiftUI

/// 좋아요한 것만 이어서 훑는 전체화면. 세로로 넘긴다.
///
/// 쇼츠와 게시물 미디어가 같은 형태로 흐르므로 화면 하나로 합쳤다 — 둘 다
/// "내가 좋아한 것"이고, 훑는 방식이 다를 이유가 없다.
///
/// 영상은 지금 보고 있는 한 편만 재생한다. 벗어나면 멈추고, 다시 오면 처음부터 튼다.
struct LikedMediaViewer: View {
    struct Item: Identifiable, Equatable {
        let url: URL?
        let full: URL?
        let isVideo: Bool
        let title: String?
        var shortID: Int? = nil
        var characterID: Int? = nil
        var id: String { (full ?? url)?.absoluteString ?? UUID().uuidString }
    }

    let items: [Item]
    let startIndex: Int
    let onClose: () -> Void

    @State private var currentIndex = 0
    @State private var muted = false
    @State private var pausedByTap = false
    @State private var resolved: [Int: ShortItem] = [:]
    @State private var failed: Set<Int> = []
    @State private var retry = 0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(items.enumerated()), id: \.offset) { offset, item in
                            page(item, isCurrent: offset == currentIndex)
                                .containerRelativeFrame(.vertical)
                                .id(offset)
                                .onScrollVisibilityChange(threshold: 0.6) { visible in
                                    guard visible else { return }
                                    currentIndex = offset
                                    pausedByTap = false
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

            VStack {
                HStack {
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(.black.opacity(0.4), in: Circle())
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 60)
        }
        .preferredColorScheme(.dark)
        .task(id: "\(currentIndex)-\(retry)") {
            guard items.indices.contains(currentIndex) else { return }
            let item = items[currentIndex]
            guard let id = item.shortID, resolved[id] == nil else { return }
            do {
                var cursor: String?
                var visited: Set<String> = []
                repeat {
                    try Task.checkCancellation()
                    let page = try await ShortsAPI.fetch(limit: 50, cursor: cursor, characterID: item.characterID)
                    if let match = page.shorts.first(where: { $0.id == id }) {
                        resolved[id] = ShortItem(feed: match)
                        failed.remove(id)
                        return
                    }
                    cursor = page.nextCursor
                } while cursor != nil && visited.insert(cursor!).inserted
                failed.insert(id)
            } catch is CancellationError { return }
            catch { failed.insert(id) }
        }
    }

    private func page(_ item: Item, isCurrent: Bool) -> some View {
        let media = item.shortID.flatMap { resolved[$0] }
        let full = item.shortID == nil ? item.full ?? item.url : media?.videoURL
        let isVideo = media.map { !$0.isPhoto } ?? item.isVideo
        return ZStack {
            if let id = item.shortID, media == nil {
                if failed.contains(id) {
                    VStack(spacing: 16) {
                        Text("미디어를 불러오지 못했어요").foregroundStyle(.white)
                        Button("다시 시도") { failed.remove(id); retry += 1 }
                    }
                } else { ProgressView().tint(.white) }
            } else if isVideo, let url = full {
                RemoteVideoPlayerView(
                    videoURL: url,
                    isPlaying: isCurrent,
                    isPaused: pausedByTap,
                    isMuted: muted
                )
            } else {
                CachedAsyncImage(url: full) { image in
                    image.resizable().scaledToFit()
                } placeholder: {
                    ProgressView().tint(.white)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture {
            guard item.isVideo else { return }
            pausedByTap.toggle()
        }
        .overlay {
            PausedIndicator(isPaused: pausedByTap && item.isVideo && isCurrent)
        }
        .overlay(alignment: .bottomTrailing) {
            if item.isVideo {
                Button { muted.toggle() } label: {
                    Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(.black.opacity(0.45), in: Circle())
                        .overlay { Circle().stroke(.white.opacity(0.22), lineWidth: 1) }
                }
                .buttonStyle(.plain)
                .padding(.trailing, 24)
                .padding(.bottom, 90)
            }
        }
        .overlay(alignment: .bottomLeading) {
            if let title = item.title, !title.isEmpty {
                Text(title)
                    .font(.app(15, weight: .bold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.5), radius: 4, y: 1)
                    .padding(.leading, 24)
                    .padding(.bottom, 96)
            }
        }
    }
}

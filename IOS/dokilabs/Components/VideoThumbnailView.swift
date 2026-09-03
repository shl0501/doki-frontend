import AVFoundation
import SwiftUI

/// 번들 영상의 첫 프레임을 뽑아 캐시한다.
///
/// 쇼츠 그리드는 한 화면에 열 몇 칸이 동시에 뜨는데, 매번 디코딩하면 스크롤이 끊긴다.
/// 파일명을 키로 메모리에 담아 두고 두 번째부터는 바로 돌려준다.
final class VideoThumbnailCache {
    static let shared = VideoThumbnailCache()

    private let cache = NSCache<NSString, UIImage>()
    private init() { cache.countLimit = 120 }

    func cached(_ resourceName: String) -> UIImage? {
        cache.object(forKey: resourceName as NSString)
    }

    /// 첫 프레임(정확히는 0.1초 지점 — 0초는 검은 프레임인 경우가 많다)을 뽑는다.
    func thumbnail(for resourceName: String) async -> UIImage? {
        if let hit = cached(resourceName) { return hit }
        guard let url = Bundle.main.url(forResource: resourceName, withExtension: "mp4")
                ?? Bundle.main.url(forResource: resourceName, withExtension: "mov")
        else { return nil }

        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        // 모자이크의 2×2 칸은 화면 2/3 폭까지 커진다. 400px로는 확대되면서 뭉개진다.
        generator.maximumSize = CGSize(width: 600, height: 1050)

        let time = CMTime(seconds: 0.1, preferredTimescale: 600)
        guard let cgImage = try? await generator.image(at: time).image else { return nil }

        let image = UIImage(cgImage: cgImage)
        cache.setObject(image, forKey: resourceName as NSString)
        return image
    }

    /// 서버 영상의 첫 프레임. 원격 자산이라 앞부분만 받아 와 디코딩한다.
    /// 캐시 키는 URL 전체라 번들 영상 키와 섞이지 않는다.
    func thumbnail(forRemote url: URL) async -> UIImage? {
        let key = url.absoluteString
        if let hit = cached(key) { return hit }

        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 600, height: 1050)

        let time = CMTime(seconds: 0.1, preferredTimescale: 600)
        guard let cgImage = try? await generator.image(at: time).image else { return nil }

        let image = UIImage(cgImage: cgImage)
        cache.setObject(image, forKey: key as NSString)
        return image
    }

    /// 서버가 미리 만들어 둔 썸네일. 그림 한 장만 받으면 되니 영상을 여는 것보다 훨씬 싸다.
    ///
    /// 첫 프레임을 뽑으려면 영상 앞부분을 받아 디코딩해야 하는데, 그리드처럼 여러 칸이
    /// 한꺼번에 뜨는 화면에서는 그만큼 느리고 데이터도 많이 쓴다.
    func thumbnail(forImage url: URL) async -> UIImage? {
        let key = url.absoluteString
        if let hit = cached(key) { return hit }
        guard let (data, _) = try? await URLSession.shared.data(from: url),
              let image = UIImage(data: data) else { return nil }
        cache.setObject(image, forKey: key as NSString)
        return image
    }
}

/// 영상 썸네일 한 칸. 뽑는 동안에는 캐릭터 색 배경으로 자리를 지킨다.
struct VideoThumbnailView: View {
    let resourceName: String?
    /// 서버에서 온 항목의 영상 주소. 썸네일이 없을 때 여기서 첫 프레임을 뽑는다.
    var remoteURL: URL? = nil
    /// 서버가 미리 만들어 둔 썸네일. **있으면 이걸 제일 먼저 쓴다.**
    var thumbnailURL: URL? = nil
    let hue: Double
    /// 격자는 빈틈없이 채우고, 전체화면 대기 썸네일은 실제 영상과 같은 비율로 맞춘다.
    var contentMode: ContentMode = .fill
    /// 전체화면에서는 실제 플레이어처럼 aspect-fit 바깥을 검게 둔다.
    var usesBlackBackground = false

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if usesBlackBackground {
                Color.black
            } else {
                LinearGradient(
                    colors: [
                        Color(hue: hue, saturation: 0.45, brightness: 0.55),
                        Color(hue: hue + 0.08, saturation: 0.6, brightness: 0.32),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }

            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            }
        }
        .task(id: taskKey) {
            // 서버 썸네일 -> 원격 영상 첫 프레임 -> 번들 영상 첫 프레임 순으로 떨어진다.
            if let thumbnailURL {
                if let hit = VideoThumbnailCache.shared.cached(thumbnailURL.absoluteString) {
                    image = hit
                    return
                }
                if let made = await VideoThumbnailCache.shared.thumbnail(forImage: thumbnailURL) {
                    image = made
                    return
                }
            }
            if let remoteURL {
                if let hit = VideoThumbnailCache.shared.cached(remoteURL.absoluteString) {
                    image = hit
                    return
                }
                // 원격 영상에서 첫 프레임을 뽑는 건 자주 실패한다 — 앞부분을 받아 디코딩해야
                // 하는데 여러 칸이 한꺼번에 그러면 밀린다. 예전에는 실패하면 그걸로 끝이라
                // (`try?` 가 nil 로 삼키고 `.task(id:)` 는 키가 그대로라 다시 안 돈다)
                // 그 칸만 영영 색 배경으로 남았다. 그래서 몇 번 더 시도한다.
                for attempt in 0..<4 {
                    if let made = await VideoThumbnailCache.shared.thumbnail(forRemote: remoteURL) {
                        image = made
                        return
                    }
                    if Task.isCancelled { return }
                    // 실패는 대개 회선이 붐벼서다. 점점 뜸하게 다시 묻는다.
                    try? await Task.sleep(for: .seconds(1 << attempt))
                    if Task.isCancelled { return }
                }
                return
            }
            guard let resourceName else { return }
            if let hit = VideoThumbnailCache.shared.cached(resourceName) {
                image = hit
                return
            }
            image = await VideoThumbnailCache.shared.thumbnail(for: resourceName)
        }
    }

    /// 원격·번들 중 실제로 쓰는 쪽이 바뀔 때만 다시 뽑게 하는 키.
    private var taskKey: String {
        thumbnailURL?.absoluteString ?? remoteURL?.absoluteString ?? resourceName ?? ""
    }
}

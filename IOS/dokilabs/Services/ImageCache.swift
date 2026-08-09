import SwiftUI
import UIKit

/// 원격 이미지 캐시 — 파일로 직접 들고 있는다.
///
/// URLCache 에 맡기지 않는 이유가 있다. 응답이 용량 대비 크면 저장 자체를 건너뛰고,
/// `Cache-Control` 이 없으면 더 보수적으로 굴어서, 300MB 로 키운 뒤에도 실제로는
/// 328KB 밖에 담겨 있지 않았다. 통제가 안 되는 계층이다.
///
/// 통화 영상은 이미 같은 방식(CallMediaCache)으로 직접 캐싱하고 있고 605MB 를
/// 문제없이 들고 있다. 이미지도 같은 방식으로 맞춘다.
///
/// 두 겹이다. 메모리(디코딩된 UIImage)와 디스크(원본 바이트). 메모리 겹이 있어야
/// 스크롤로 셀이 재사용될 때마다 다시 디코딩하지 않는다 — 큰 이미지는 디코딩 자체가
/// 눈에 띄게 무겁다.
final class ImageCache {
    static let shared = ImageCache()

    /// 총량 상한. 넘으면 오래 안 쓴 파일부터 지운다.
    private static let diskLimit: UInt64 = 400 * 1024 * 1024

    private let memory = NSCache<NSURL, UIImage>()
    private let directory: URL
    private let io = DispatchQueue(label: "imagecache.io", qos: .utility)
    private var inFlight: Set<URL> = []
    private let lock = NSLock()

    private init() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        directory = caches.appendingPathComponent("images", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // 디코딩된 비트맵 기준. 원본 바이트가 아니라 픽셀이 차지하는 양이다.
        memory.totalCostLimit = 80 * 1024 * 1024
    }

    /// URL 경로를 그대로 파일명으로 눌러 담는다(캐릭터·자산 id 가 들어가 충돌하지 않는다).
    private func fileURL(for remote: URL) -> URL {
        var name = remote.path
        if name.hasPrefix("/") { name.removeFirst() }
        name = name.replacingOccurrences(of: "/", with: "_")
        return directory.appendingPathComponent(name.isEmpty ? "image" : name)
    }

    /// 이미 메모리에 있으면 즉시 준다. 첫 프레임에서 깜빡임 없이 그리기 위한 경로다.
    func cached(_ remote: URL) -> UIImage? {
        memory.object(forKey: remote as NSURL)
    }

    func load(_ remote: URL) async -> UIImage? {
        if let hit = memory.object(forKey: remote as NSURL) { return hit }

        let local = fileURL(for: remote)
        if let image = await decode(at: local) {
            store(image, for: remote)
            return image
        }

        guard let data = await download(remote) else { return nil }
        io.async { try? data.write(to: local, options: .atomic); self.trimIfNeeded() }
        guard let image = UIImage(data: data) else { return nil }
        let prepared = await image.byPreparingForDisplay() ?? image
        store(prepared, for: remote)
        return prepared
    }

    private func store(_ image: UIImage, for remote: URL) {
        let cost = Int(image.size.width * image.size.height * image.scale * image.scale * 4)
        memory.setObject(image, forKey: remote as NSURL, cost: cost)
    }

    private func decode(at local: URL) async -> UIImage? {
        await withCheckedContinuation { continuation in
            io.async {
                guard
                    let data = try? Data(contentsOf: local),
                    let image = UIImage(data: data)
                else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: image)
            }
        }
    }

    private func download(_ remote: URL) async -> Data? {
        lock.lock()
        let running = inFlight.contains(remote)
        if !running { inFlight.insert(remote) }
        lock.unlock()

        defer {
            lock.lock()
            inFlight.remove(remote)
            lock.unlock()
        }

        guard
            let (data, response) = try? await URLSession.shared.data(from: remote),
            let http = response as? HTTPURLResponse,
            (200..<300).contains(http.statusCode)
        else { return nil }
        return data
    }

    /// 총량이 상한을 넘으면 오래 안 쓴 파일부터 지운다.
    ///
    /// 상한이 없으면 캐시가 무한히 커진다. iOS 가 저장공간 부족 시 Caches 를 통째로
    /// 비우는데, 그렇게 날아가면 다음 실행이 전부 다시 받는다 — 우리가 관리하는 편이 낫다.
    private func trimIfNeeded() {
        let keys: [URLResourceKey] = [.contentAccessDateKey, .fileSizeKey]
        guard
            let files = try? FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: keys
            )
        else { return }

        var entries: [(url: URL, date: Date, size: UInt64)] = []
        var total: UInt64 = 0
        for file in files {
            let values = try? file.resourceValues(forKeys: Set(keys))
            let size = UInt64(values?.fileSize ?? 0)
            let date = values?.contentAccessDate ?? .distantPast
            entries.append((file, date, size))
            total += size
        }
        guard total > Self.diskLimit else { return }

        for entry in entries.sorted(by: { $0.date < $1.date }) {
            try? FileManager.default.removeItem(at: entry.url)
            total -= min(total, entry.size)
            if total <= Self.diskLimit / 2 { break }
        }
    }
}

/// `AsyncImage` 대체. 캐시를 거치고, 이미 있으면 첫 프레임부터 그린다.
///
/// AsyncImage 는 메모리 캐시가 없어 뷰가 다시 만들어질 때마다 다시 디코딩하고,
/// 목록에서 셀이 재사용될 때마다 빈칸부터 시작한다.
struct CachedAsyncImage<Content: View, Placeholder: View>: View {
    let url: URL?
    @ViewBuilder var content: (Image) -> Content
    @ViewBuilder var placeholder: () -> Placeholder

    @State private var image: UIImage?

    init(
        url: URL?,
        @ViewBuilder content: @escaping (Image) -> Content,
        @ViewBuilder placeholder: @escaping () -> Placeholder
    ) {
        self.url = url
        self.content = content
        self.placeholder = placeholder
        // 메모리에 있으면 초기값으로 넣어 첫 프레임부터 그린다(깜빡임 제거).
        _image = State(initialValue: url.flatMap { ImageCache.shared.cached($0) })
    }

    var body: some View {
        Group {
            if let image {
                content(Image(uiImage: image))
            } else {
                placeholder()
            }
        }
        .task(id: url) {
            guard image == nil, let url else { return }
            image = await ImageCache.shared.load(url)
        }
    }
}

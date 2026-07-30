import Foundation

/// 통화 영상 로컬 캐시.
///
/// 원격 URL 을 그대로 재생하면 클립이 바뀔 때마다 네트워크에서 새로 받느라 첫 프레임이
/// 늦고 검은 화면이 뜬다. 통화에 쓰는 클립은 수가 적고 고정이라 미리 파일로 받아 두고
/// 로컬 경로로 재생한다.
///
/// 조회(`playbackURL`)는 동기다 — 플레이어가 프레임 단위로 물어보기 때문. 받은 게 없으면
/// 원격 URL 을 그대로 돌려주므로 캐시가 비어 있어도 재생은 된다.
final class CallMediaCache {
    static let shared = CallMediaCache()

    private let directory: URL
    private let lock = NSLock()
    private var inFlight: Set<URL> = []

    private init() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        directory = caches.appendingPathComponent("callmedia", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    /// 원격 URL 경로를 그대로 파일명으로 눌러 담는다(캐릭터·clip_key 가 들어가 충돌하지 않고,
    /// 앱을 다시 켜도 같은 이름이라 재사용된다).
    private func fileURL(for remote: URL) -> URL {
        var name = remote.path
        if name.hasPrefix("/") { name.removeFirst() }
        name = name.replacingOccurrences(of: "/", with: "_")
        return directory.appendingPathComponent(name.isEmpty ? "media.mp4" : name)
    }

    /// 재생에 쓸 URL. 받아 둔 파일이 있으면 로컬, 없으면 원격.
    func playbackURL(for remote: URL) -> URL {
        let local = fileURL(for: remote)
        return FileManager.default.fileExists(atPath: local.path) ? local : remote
    }

    func isCached(_ remote: URL) -> Bool {
        FileManager.default.fileExists(atPath: fileURL(for: remote).path)
    }

    /// 백그라운드로 미리 받아 둔다. 이미 있거나 받는 중이면 건너뛴다.
    /// 완료되면 `onCached` 가 메인 스레드에서 불린다(호출부가 로컬 URL 로 갈아끼울 수 있게).
    func prefetch(_ remotes: [URL], onCached: (() -> Void)? = nil) {
        for remote in remotes {
            guard !isCached(remote) else { continue }

            lock.lock()
            let alreadyRunning = inFlight.contains(remote)
            if !alreadyRunning { inFlight.insert(remote) }
            lock.unlock()
            guard !alreadyRunning else { continue }

            let destination = fileURL(for: remote)
            URLSession.shared.downloadTask(with: remote) { [weak self] tempURL, response, _ in
                guard let self else { return }
                defer {
                    self.lock.lock()
                    self.inFlight.remove(remote)
                    self.lock.unlock()
                }
                guard let tempURL,
                      let http = response as? HTTPURLResponse,
                      (200..<300).contains(http.statusCode) else { return }
                // 같은 파일을 동시에 받았을 수 있으니 덮어쓰기로 정리한다.
                try? FileManager.default.removeItem(at: destination)
                guard (try? FileManager.default.moveItem(at: tempURL, to: destination)) != nil else {
                    return
                }
                if let onCached {
                    DispatchQueue.main.async(execute: onCached)
                }
            }.resume()
        }
    }
}

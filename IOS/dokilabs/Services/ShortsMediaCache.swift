import CryptoKit
import Foundation

/// 쇼츠 영상을 끝까지 받은 뒤 로컬 파일로 넘기는 캐시.
///
/// 쇼츠는 짧은 MP4인데 앞부분만 Range 로 받아 재생하면, 사용자가 중간을 눌렀을 때
/// 색인과 본문을 서로 다른 요청으로 다시 받아야 한다. 한 편을 하나의 요청으로 끝까지
/// 받은 뒤 재생하면 최초 대기는 조금 생기지만 재생·탐색 중에는 네트워크를 전혀 쓰지 않는다.
actor ShortsMediaCache {
    static let shared = ShortsMediaCache()

    /// 쇼츠가 통화 클립 캐시를 밀어내지 않도록 별도 폴더와 별도 상한을 쓴다.
    private static let capacity: Int64 = 300_000_000
    private let directory: URL

    private enum CacheError: LocalizedError {
        case badResponse
        case emptyFile

        var errorDescription: String? {
            switch self {
            case .badResponse: LocaleStore.text("영상 서버 응답이 올바르지 않습니다.")
            case .emptyFile: LocaleStore.text("받은 영상 파일이 비어 있습니다.")
            }
        }
    }

    private init() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        directory = caches.appendingPathComponent("shorts-media", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    /// 캐시에 있으면 즉시, 없으면 **전체 파일 다운로드가 끝난 뒤** 로컬 URL 을 돌려준다.
    /// 호출 Task 를 취소하면 URLSession 다운로드도 같이 취소된다.
    func localURL(for remote: URL) async throws -> URL {
        guard !remote.isFileURL else { return remote }

        let local = fileURL(for: remote)
        if validFileExists(at: local) {
            touch(local)
            trace("cache-hit", remote: remote, bytes: fileSize(at: local), seconds: 0)
            return local
        }

        let startedAt = Date()
        let (temporary, response) = try await URLSession.shared.download(from: remote)
        try Task.checkCancellation()

        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            throw CacheError.badResponse
        }
        let bytes = fileSize(at: temporary)
        guard bytes > 0 else { throw CacheError.emptyFile }

        // 완성되지 않은 파일은 캐시 이름으로 보이지 않게 URLSession 임시 파일에 두고,
        // 끝까지 성공한 뒤에만 한 번에 옮긴다.
        try? FileManager.default.removeItem(at: local)
        try FileManager.default.moveItem(at: temporary, to: local)
        touch(local)
        trim()

        trace("downloaded", remote: remote, bytes: bytes,
              seconds: Date().timeIntervalSince(startedAt))
        return local
    }

    private func fileURL(for remote: URL) -> URL {
        let digest = SHA256.hash(data: Data(remote.absoluteString.utf8))
        let name = digest.map { String(format: "%02x", $0) }.joined()
        let ext = remote.pathExtension.isEmpty ? "mp4" : remote.pathExtension
        return directory.appendingPathComponent(name).appendingPathExtension(ext)
    }

    private func validFileExists(at url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path) && fileSize(at: url) > 0
    }

    private func fileSize(at url: URL) -> Int64 {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey])
        return Int64(values?.fileSize ?? 0)
    }

    private func touch(_ url: URL) {
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
    }

    /// 상한을 넘으면 오래 안 본 완성 파일부터 버린다.
    private func trim() {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: Array(keys)
        ) else { return }

        var entries: [(url: URL, date: Date, size: Int64)] = []
        var total: Int64 = 0
        for file in files {
            guard let values = try? file.resourceValues(forKeys: keys) else { continue }
            let size = Int64(values.fileSize ?? 0)
            entries.append((file, values.contentModificationDate ?? .distantPast, size))
            total += size
        }

        for entry in entries.sorted(by: { $0.date < $1.date }) where total > Self.capacity {
            guard (try? FileManager.default.removeItem(at: entry.url)) != nil else { continue }
            total -= entry.size
        }
    }

    /// 시뮬레이터 콘솔과 Crashlytics 양쪽에서 실제 다운로드 시간을 확인할 수 있게 남긴다.
    private func trace(_ event: String, remote: URL, bytes: Int64, seconds: TimeInterval) {
        let line = String(
            format: "[ShortsMediaCache] %@ bytes=%lld seconds=%.3f file=%@",
            event, bytes, seconds, remote.lastPathComponent
        )
        print(line)
        AppTrace.send(line)
    }
}

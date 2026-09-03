import AVFoundation
import CryptoKit
import Foundation

/// AVPlayer 와 네트워크 사이에 끼어 앉아, 요구하는 바이트를 캐시나 CDN 에서 가져다주는 층.
///
/// 왜 필요한가
/// ----------
/// AVPlayer 에 `https://` 주소를 그냥 주면 재생기가 알아서 받아 버려서, 우리가 미리 받아
/// 둔 앞부분이 디스크에 있어도 쓸 방법이 없다. 주소의 스킴을 바꿔 넘기면 재생기가 그
/// 주소를 열 줄 몰라 **우리에게 물어본다.** 그때 끼어든다.
///
///     AVPlayer  ──> 이 클래스 ──┬─> 디스크 (받아 둔 구간)
///                              └─> CDN (없는 구간만 Range 로)
///
/// 절대 막지 않는다
/// ---------------
/// 처음 만들 때는 요청이 오면 **다 받을 때까지 기다렸다가** 한 번에 답하게 짰다. 큐가
/// 통째로 묶여서 다른 영상은 물론 프로필 영상까지 멈췄고, 재생기는 기다리다 포기해
/// `unsupported URL` 을 냈다.
///
/// 그래서 지금은
///
///     · 요청이 오면 목록에 담아 두기만 하고 즉시 돌아온다
///     · 백그라운드로 받으면서, 바이트가 도착할 때마다 **줄 수 있는 만큼 나눠 답한다**
///     · 다 채워진 요청부터 완료 처리한다
///
/// 받은 구간은 파일에 그대로 적어 둔다. 중간부터 보려고 건너뛰면 그 자리부터 새로 받고,
/// 보유 구간이 띄엄띄엄해져도 장부(`ranges`)가 어디를 갖고 있는지 기억한다.
final class StreamingCache: NSObject {
    static let shared = StreamingCache()

    /// 우리 손을 거치게 하려고 붙이는 가짜 스킴.
    static let scheme = "dokistream"
    /// 미리 받아 둘 앞부분 크기. 색인 + 초반 2초 남짓.
    static let headBytes = 1_200_000

    /// 이만큼 앞이면 순서대로 받길 기다리지 않고 그 자리로 건너뛴다.
    ///
    /// 2MB 는 이 화질에서 3~4초 분량이다. 그보다 가까우면 이어받는 게 빠르고,
    /// 멀면 기다리는 시간이 새로 여는 시간(왕복 한 번)보다 길어진다.
    private static let seekGap = 2_000_000

    /// 상태를 건드리는 모든 일이 이 큐에서 돈다. **여기서 기다리는 코드는 없어야 한다.**
    private let queue = DispatchQueue(label: "streaming-cache")
    private lazy var session = URLSession(configuration: .default,
                                          delegate: self, delegateQueue: nil)
    private let root: URL
    private var states: [URL: State] = [:]
    private var taskOwners: [URLSessionTask: (url: URL, offset: Int, end: Int?)] = [:]

    /// 영상 한 편의 상태.
    private final class State {
        let file: URL
        var total: Int?
        /// 받아 둔 바이트 구간들(정렬·병합된 상태).
        var ranges: [Range<Int>] = []
        /// 아직 답하지 못한 재생기 요청들.
        var pending: [AVAssetResourceLoadingRequest] = []
        /// 지금 돌고 있는 다운로드들. **자리마다 하나, 전체 상한 셋.**
        ///
        /// 처음에는 URL 당 하나만 뒀다 — 요청마다 새로 열면 작은 Range 수십 개가
        /// 서로를 취소했기 때문이다. 그런데 mp4 는 색인과 본문이 떨어져 있어,
        /// 중간을 찍으면 재생기가 멀리 떨어진 두 자리를 **동시에** 요구한다.
        /// 슬롯이 하나면 두 요청이 데이터가 올 때마다 서로의 다운로드를 취소해
        /// 아무도 못 끝낸다 — 중간 탐색이 멎고, 그 취소 폭풍이 같은 호스트의
        /// 연결을 다 먹어 다음 영상까지 굶던 원인이다.
        var tasks: Set<URLSessionDataTask> = []

        init(file: URL) { self.file = file }

        /// `offset` 부터 연속으로 갖고 있는 마지막 위치(그 자리는 미포함).
        func availableEnd(from offset: Int) -> Int {
            for r in ranges where r.contains(offset) { return r.upperBound }
            return offset
        }

        func has(_ offset: Int) -> Bool {
            ranges.contains { $0.contains(offset) }
        }

        func merge(_ new: Range<Int>) {
            ranges.append(new)
            ranges.sort { $0.lowerBound < $1.lowerBound }
            var merged: [Range<Int>] = []
            for r in ranges {
                if let last = merged.last, r.lowerBound <= last.upperBound {
                    merged[merged.count - 1] = last.lowerBound..<max(last.upperBound, r.upperBound)
                } else {
                    merged.append(r)
                }
            }
            ranges = merged
        }
    }

    private override init() {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        root = base.appendingPathComponent("streaming", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        super.init()
    }

    // MARK: - 바깥에서 쓰는 것

    /// 앞부분만 미리 받아 둔다. 넘어오는 순간 기다림 없이 재생을 시작하기 위한 것이다.
    func prefetchHead(_ remote: URL, bytes: Int = headBytes) {
        queue.async {
            let state = self.state(for: remote)
            let end = state.availableEnd(from: 0)
            guard end < bytes else { return }
            self.ensureDownload(remote, covering: end, upTo: bytes)
        }
    }

    /// 재생기에 넘길 아이템. 우리를 거치도록 스킴을 바꾼 주소로 만든다.
    func playerItem(for remote: URL) -> AVPlayerItem {
        var comps = URLComponents(url: remote, resolvingAgainstBaseURL: false)
        comps?.scheme = Self.scheme
        let asset = AVURLAsset(url: comps?.url ?? remote)
        asset.resourceLoader.setDelegate(self, queue: queue)
        return AVPlayerItem(asset: asset)
    }

    // MARK: - 안쪽

    private func state(for remote: URL) -> State {
        if let existing = states[remote] { return existing }
        let digest = SHA256.hash(data: Data(remote.absoluteString.utf8))
        let name = digest.map { String(format: "%02x", $0) }.joined()
        let file = root.appendingPathComponent(name).appendingPathExtension("mp4")
        let fresh = State(file: file)
        // 지난 실행에서 남은 파일은 어디까지 받았는지 알 수 없으니 지우고 다시 받는다.
        try? FileManager.default.removeItem(at: file)
        FileManager.default.createFile(atPath: file.path, contents: nil)
        states[remote] = fresh
        return fresh
    }

    private func origin(from proxied: URL?) -> URL? {
        guard let proxied, var comps = URLComponents(url: proxied, resolvingAgainstBaseURL: false)
        else { return nil }
        comps.scheme = "https"
        return comps.url
    }

    /// `offset` 이 곧 채워질 자리인지 보고, 아니면 거기서부터 다시 받는다.
    ///
    /// 활성 다운로드가 그 자리를 **곧** 지나갈 참이면 아무것도 하지 않는다. 기다리면
    /// 도착하고, 갈아타면 이미 받아 둔 사이 구간을 버리게 된다.
    ///
    /// 다만 "곧" 에 상한을 둔다. 15초짜리 영상 한가운데를 찍으면 offset 이 지금
    /// 받는 자리보다 몇 MB 앞인데, 예전에는 그 사이를 순서대로 다 받을 때까지 화면이
    /// 검은 채로 기다렸다. `seekGap` 보다 멀면 기다리지 않고 그 자리로 건너뛴다.
    ///
    /// `upTo` 를 주면 그 자리까지만 받는다. **미리 받기에는 반드시 줘야 한다** —
    /// 안 주면 끝까지 받아서, 다음 편들 전체가 동시에 흐르며 지금 보는 영상을 밀어낸다.
    private func ensureDownload(_ remote: URL, covering offset: Int, upTo: Int? = nil) {
        let state = self.state(for: remote)
        // 어떤 내려받기가 그 자리를 곧 지나갈 참이면 그대로 둔다.
        for (task, owner) in taskOwners where owner.url == remote {
            guard task.state == .running else { continue }
            let gap = offset - owner.offset
            let reaches = owner.end.map { $0 > offset } ?? true
            if gap >= 0, gap < Self.seekGap, reaches { return }
        }
        // 남을 취소하지 않고 새로 연다. 다만 무한히 쌓이면 회선을 다 먹으므로,
        // 셋을 넘기면 지금 필요한 자리에서 제일 동떨어진 것 하나를 접는다.
        if state.tasks.count >= 3 {
            let farthest = state.tasks.max { a, b in
                abs((taskOwners[a]?.offset ?? 0) - offset)
                    < abs((taskOwners[b]?.offset ?? 0) - offset)
            }
            farthest?.cancel()   // 정리는 didCompleteWithError 가 한다
        }

        var request = URLRequest(url: remote)
        let range = upTo.map { "bytes=\(offset)-\($0 - 1)" } ?? "bytes=\(offset)-"
        request.setValue(range, forHTTPHeaderField: "Range")
        let task = session.dataTask(with: request)
        state.tasks.insert(task)
        taskOwners[task] = (remote, offset, upTo)
        task.resume()
    }

    /// 받아 둔 것으로 답할 수 있는 요청들에 **줄 수 있는 만큼** 답한다.
    ///
    /// 다 못 채워도 괜찮다. 재생기는 부분 응답을 받아 가며 재생하고, 나머지는 다음
    /// 바이트가 도착할 때 이어서 준다.
    private func pump(_ remote: URL) {
        let state = self.state(for: remote)
        guard let handle = try? FileHandle(forReadingFrom: state.file) else { return }
        defer { try? handle.close() }

        var stillPending: [AVAssetResourceLoadingRequest] = []
        for request in state.pending {
            if request.isCancelled {
                continue
            }
            if let info = request.contentInformationRequest, let total = state.total {
                info.contentType = AVFileType.mp4.rawValue
                info.isByteRangeAccessSupported = true
                info.contentLength = Int64(total)
            }
            guard let dataRequest = request.dataRequest else {
                if state.total != nil { request.finishLoading() } else { stillPending.append(request) }
                continue
            }

            let cursor = Int(dataRequest.currentOffset)
            let end = dataRequest.requestsAllDataToEndOfResource
                ? (state.total ?? Int.max)
                : Int(dataRequest.requestedOffset) + dataRequest.requestedLength

            let available = state.availableEnd(from: cursor)
            if available > cursor {
                let length = min(available, end) - cursor
                if length > 0 {
                    try? handle.seek(toOffset: UInt64(cursor))
                    if let chunk = try? handle.read(upToCount: length), !chunk.isEmpty {
                        dataRequest.respond(with: chunk)
                    }
                }
            }

            if Int(dataRequest.currentOffset) >= end {
                request.finishLoading()
            } else {
                stillPending.append(request)
                // 아직 없는 자리라면 거기서부터 받기 시작한다(중간부터 보기).
                let need = Int(dataRequest.currentOffset)
                if !state.has(need) {
                    ensureDownload(remote, covering: need)
                }
            }
        }
        state.pending = stillPending
    }
}

// MARK: - 재생기가 물어보면

extension StreamingCache: AVAssetResourceLoaderDelegate {
    /// 이름을 정확히 맞춰야 한다 — `shouldWaitForLoadingOfRequestedResource` 다.
    /// `shouldWaitForLoadingOf` 로 적으면 프로토콜의 다른 메서드로 읽혀 **한 번도 안 불리고**,
    /// 재생기는 이 스킴을 열 방법이 없어 `unsupported URL`(-1002)로 죽는다.
    func resourceLoader(
        _ resourceLoader: AVAssetResourceLoader,
        shouldWaitForLoadingOfRequestedResource loadingRequest: AVAssetResourceLoadingRequest
    ) -> Bool {
        guard let remote = origin(from: loadingRequest.request.url) else { return false }
        // 이 메서드는 이미 우리 큐에서 불린다(setDelegate 에 그 큐를 줬다). 담아만 두고
        // 즉시 돌아간다 — 여기서 기다리면 다른 요청이 전부 막힌다.
        let state = self.state(for: remote)
        state.pending.append(loadingRequest)

        let start = loadingRequest.dataRequest.map { Int($0.currentOffset) } ?? 0
        if state.total == nil || !state.has(start) {
            ensureDownload(remote, covering: state.has(start) ? state.availableEnd(from: start) : start)
        }
        pump(remote)
        return true
    }

    func resourceLoader(
        _ resourceLoader: AVAssetResourceLoader,
        didCancel loadingRequest: AVAssetResourceLoadingRequest
    ) {
        guard let remote = origin(from: loadingRequest.request.url) else { return }
        let state = self.state(for: remote)
        state.pending.removeAll { $0 === loadingRequest }
        // 화면을 떠나면(에셋이 해제되면) 요청이 전부 취소로 들어온다. 그런데 끝까지
        // 받는 다운로드는 요청과 무관하게 계속 흘러서, 몇 편 보고 나면 그 유령들이
        // 회선을 다 차지했다. 잠깐 기다렸다가 — 일시정지 사이의 빈틈과 구별하려고 —
        // 여전히 기다리는 요청이 없으면 접는다. 앞부분 미리 받기(끝이 정해진 것)는
        // 곧 끝나므로 그대로 둔다.
        queue.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self, let state = self.states[remote], state.pending.isEmpty else { return }
            for task in state.tasks where self.taskOwners[task]?.end == nil {
                task.cancel()
            }
        }
    }
}

// MARK: - 받는 쪽

extension StreamingCache: URLSessionDataDelegate {
    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        queue.async {
            guard let owner = self.taskOwners[dataTask] else {
                completionHandler(.cancel); return
            }
            // Content-Range 의 "/전체" 로 파일 크기를 알아낸다. 따로 물어볼 필요가 없다.
            if let http = response as? HTTPURLResponse,
               let value = http.value(forHTTPHeaderField: "Content-Range"),
               let tail = value.split(separator: "/").last, let total = Int(tail) {
                self.state(for: owner.url).total = total
            }
            self.pump(owner.url)
            completionHandler(.allow)
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        queue.async {
            guard let owner = self.taskOwners[dataTask] else { return }
            let state = self.state(for: owner.url)
            let offset = owner.offset
            if let handle = try? FileHandle(forWritingTo: state.file) {
                try? handle.seek(toOffset: UInt64(offset))
                try? handle.write(contentsOf: data)
                try? handle.close()
            }
            state.merge(offset..<(offset + data.count))
            self.taskOwners[dataTask] = (owner.url, offset + data.count, owner.end)
            self.pump(owner.url)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        queue.async {
            guard let owner = self.taskOwners.removeValue(forKey: task) else { return }
            let state = self.state(for: owner.url)
            if let dataTask = task as? URLSessionDataTask { state.tasks.remove(dataTask) }
            self.pump(owner.url)
        }
    }
}

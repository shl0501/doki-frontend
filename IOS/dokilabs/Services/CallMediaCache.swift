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

    /// 이 용량을 넘으면 오래 안 본 것부터 지운다.
    ///
    /// 클립은 한 편이 수십 MB라 캐릭터·단계를 몇 번 돌면 금방 몇 GB가 된다. 상한이 없으면
    /// 앱이 기기 저장공간을 계속 먹다가 iOS 가 캐시 폴더를 통째로 비우고, 그러면 모아 둔
    /// 게 한꺼번에 사라진다. 우리가 먼저 조금씩 버리는 게 낫다.
    private static let capacity: Int64 = 2_000_000_000

    private let directory: URL
    private let lock = NSLock()
    private var inFlight: Set<URL> = []
    private var inFlightTasks: [URL: URLSessionDownloadTask] = [:]
    private var drainURL: URL?
    /// 배경 줄에 아직 남은 것(지금 받는 한 편 포함). `appendDraining` 이 이 뒤에 붙인다.
    private var drainPending: [URL] = []
    /// 지금 살아 있는 배경 다운로드 줄의 번호. 통화를 나가거나 새로 시작하면 올려서
    /// 돌고 있던 줄을 버린다.
    private var drainToken = 0
    /// 지금 당장 필요한 다운로드가 몇 건 도는 중인지. 0 보다 크면 배경 줄은 쉰다.
    private var urgentCount = 0
    /// 급한 것에 자리를 내주고 세워 둔 배경 줄. 급한 게 끝나면 여기서 이어 간다.
    private var parkedDrain: [URL]?
    /// 배경 줄이 언제 시작했고 무엇을 받기로 했는지. 다 받은 뒤 총 시간을 알려 주려고 든다.
    private var drainStartedAt: Date?
    private var drainTargets: [URL] = []
    private var drainDone: ((Double, Int64, Int) -> Void)?
    /// 이 URL 이 다 받아지기를 기다리고 있는 쪽들. 다 받으면 로컬 URL 을 들고 깨운다.
    private var waiters: [URL: [(URL) -> Void]] = [:]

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
        guard FileManager.default.fileExists(atPath: local.path) else { return remote }
        // 지금 봤다고 도장을 찍어 둔다. 정리할 때 이걸 보고 오래된 것부터 버린다.
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: local.path)
        return local
    }

    func isCached(_ remote: URL) -> Bool {
        FileManager.default.fileExists(atPath: fileURL(for: remote).path)
    }

    /// 파일이 **끝까지** 받아지기를 기다렸다가 로컬 URL 을 넘긴다.
    ///
    /// 절반만 받은 상태로 재생을 시작하면 트는 순간 버퍼링에 걸려 끊긴다. 통화 클립은
    /// 길어야 몇 초짜리라 통째로 받고 트는 편이 낫다.
    ///
    /// `timeout` 안에 못 받으면 원격 URL 을 그대로 넘긴다 — 못 트는 것보다는 스트리밍이 낫다.
    /// 완료는 항상 메인 스레드에서, 정확히 한 번만 불린다.
    func localURL(for remote: URL, timeout: TimeInterval, completion: @escaping (URL) -> Void) {
        if remote.isFileURL {
            completion(remote)
            return
        }
        let local = fileURL(for: remote)
        if FileManager.default.fileExists(atPath: local.path) {
            completion(local)
            return
        }

        // settled 는 메인에서만 건드린다(깨우는 쪽도 타임아웃도 메인이다).
        var settled = false
        let finish: (URL) -> Void = { url in
            guard !settled else { return }
            settled = true
            completion(url)
        }

        lock.lock()
        waiters[remote, default: []].append(finish)
        lock.unlock()

        prefetch([remote])

        DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { finish(remote) }
    }

    /// 여러 편을 한꺼번에 받되, **다 끝나야** 알려 준다.
    ///
    /// 통화 시작 다운로드가 실제로 몇 초인지 재려고 둔 자리다. 한 편씩의 완료로는
    /// "통화가 붙기까지 얼마나 기다렸나"를 알 수 없다 — 마지막 한 편이 기준이다.
    /// 실패한 편은 세지 않는다(받힌 것만 ok 로 친다).
    func prefetchAll(
        _ remotes: [URL],
        timeout: TimeInterval = 120,
        onDone: @escaping (_ seconds: Double, _ bytes: Int64, _ ok: Int, _ total: Int) -> Void
    ) {
        let targets = Array(Set(remotes))
        guard !targets.isEmpty else { onDone(0, 0, 0, 0); return }

        let startedAt = Date()
        var remaining = targets.count

        for url in targets {
            localURL(for: url, timeout: timeout) { [weak self] _ in
                remaining -= 1
                guard remaining == 0, let self else { return }
                let done = targets.filter { self.isCached($0) }
                let bytes = done.reduce(Int64(0)) { $0 + self.fileSize(of: $1) }
                onDone(Date().timeIntervalSince(startedAt), bytes, done.count, targets.count)
            }
        }
    }

    /// 받아 둔 파일 크기. 없으면 0.
    private func fileSize(of remote: URL) -> Int64 {
        let local = fileURL(for: remote)
        let attrs = try? FileManager.default.attributesOfItem(atPath: local.path)
        return (attrs?[.size] as? NSNumber)?.int64Value ?? 0
    }

    /// 앞에서부터 **하나씩 순서대로** 받는다.
    ///
    /// 셋을 동시에 걸면 좁은 회선을 나눠 쓰게 돼서 제일 먼저 필요한 것이 제일 늦게 도착한다.
    /// 이 회선(약 1.2MB/s)에서 5MB 짜리 하나는 혼자 받으면 4초, 셋이 나눠 받으면 11초다.
    /// 재생 순서대로 한 개씩 받아야 첫 클립이 가장 빨리 준비된다.
    func prefetchOrdered(_ remotes: [URL]) {
        guard let head = remotes.first else { return }
        let rest = Array(remotes.dropFirst())
        guard !head.isFileURL, !isCached(head) else {
            prefetchOrdered(rest)
            return
        }
        localURL(for: head, timeout: 120) { [weak self] _ in
            self?.prefetchOrdered(rest)
        }
    }

    /// 통화가 붙은 뒤, 이번 단계 클립을 뒤에서 한 편씩 계속 받아 둔다.
    ///
    /// 턴마다 서버가 클립 하나를 고르는데, 그때 받기 시작하면 말이 흐르는 6~10초 안에
    /// 8MB 를 받아야 한다. 회선이 좁으면 못 맞추고 그 몇 초가 멈춤으로 보인다.
    /// 통화가 붙은 순간부터 뒤에서 미리 받아 두면 고른 클립이 이미 손에 있을 확률이 올라간다.
    ///
    /// **한 편씩** 받는 게 중요하다. 한꺼번에 걸면 지금 당장 화면에 뜰 클립과 회선을
    /// 다투게 돼, 미리 받으려던 게 오히려 재생을 늦춘다.
    ///
    /// 통화를 나가면 반드시 `stopDraining()` 으로 끊는다 — 안 그러면 화면을 떠난 뒤에도
    /// 수백 MB 를 계속 받는다.
    func startDraining(_ remotes: [URL], onDone: ((_ seconds: Double, _ bytes: Int64, _ total: Int) -> Void)? = nil) {
        lock.lock()
        drainToken += 1
        let token = drainToken
        drainStartedAt = Date()
        drainTargets = remotes
        drainDone = onDone
        lock.unlock()
        drain(remotes, token: token)
    }

    /// 돌고 있는 배경 줄 **뒤에** 붙인다. 줄이 없으면 새로 시작한다.
    ///
    /// 연결 화면이 마감 안에 못 받은 것을 줄에 넘기고, 통화 화면이 나머지를 이 뒤에 붙인다.
    /// `startDraining` 으로 갈아 끼우면 연결 화면이 남긴 것(이번 단계 인사·대기·말하기)이
    /// 버려지고, 따로 줄을 하나 더 세우면 두 줄이 회선을 나눠 쓴다. 한 줄에서 순서대로 받는다.
    /// 이미 줄에 있거나 받아 둔 것은 다시 넣지 않는다.
    func appendDraining(_ remotes: [URL], onDone: ((_ seconds: Double, _ bytes: Int64, _ total: Int) -> Void)? = nil) {
        lock.lock()
        let pending = parkedDrain ?? drainPending
        var seen = Set<URL>()
        let merged = (pending + remotes).filter { seen.insert($0).inserted }
        drainToken += 1
        let token = drainToken
        if drainStartedAt == nil { drainStartedAt = Date() }
        drainTargets = merged
        if let onDone { drainDone = onDone }
        parkedDrain = nil
        lock.unlock()
        // 지금 받는 한 편이 맨 앞에 남아 있어도 다시 받지 않는다 — `prefetch` 가 받는 중인 것을
        // 건너뛰고, 새 줄은 그 완료를 기다렸다가 다음으로 간다.
        drain(merged, token: token)
    }

    /// 이 URL 들을 받던 중이면 끊는다. 연결을 취소할 때 연결 화면이 건 다운로드를 멈춘다.
    func cancel(_ remotes: [URL]) {
        lock.lock()
        let tasks = remotes.compactMap { inFlightTasks[$0] }
        lock.unlock()
        tasks.forEach { $0.cancel() }
    }

    func stopDraining() {
        lock.lock()
        drainToken += 1
        let task = drainURL.flatMap { inFlightTasks[$0] }
        drainURL = nil
        drainPending = []
        parkedDrain = nil
        drainDone = nil
        drainStartedAt = nil
        drainTargets = []
        lock.unlock()
        task?.cancel()
    }

    /// 지금 화면에 뜰 클립을 받는 동안 배경 줄을 세운다.
    ///
    /// 안 받힌 클립을 틀어야 하면 원격 URL 로 스트리밍한다 — 멈추지는 않는다. 다만 그때
    /// 배경 다운로드가 같은 회선을 물고 있으면 그 버퍼링이 그만큼 길어진다. 좁은 회선일수록
    /// 손해가 커서, 급한 것이 끝날 때까지 배경은 잠시 쉬게 한다.
    ///
    /// 겹쳐 불릴 수 있으므로 세어서 0 이 될 때만 다시 흐른다.
    func pauseDraining() {
        lock.lock()
        urgentCount += 1
        lock.unlock()
    }

    /// 지금 틀어야 하는 클립을 받는다.
    ///
    /// 받는 동안 배경 줄을 세우고, **끝나면 성공이든 실패든 반드시 다시 흐르게 한다.**
    /// 성공 콜백만 보고 풀면 다운로드가 깨졌을 때 배경 줄이 영영 서 있게 된다.
    ///
    /// 기다리지는 않는다 — 호출부는 곧바로 `playbackURL` 로 원격을 받아 스트리밍을 시작한다.
    /// 여기서 받아 둔 건 다음번(같은 클립이 또 뽑힐 때)을 위한 것이다.
    func fetchNow(_ remote: URL, onDone: ((URL) -> Void)? = nil) {
        guard !isCached(remote) else {
            onDone?(fileURL(for: remote))
            return
        }
        pauseDraining()
        localURL(for: remote, timeout: 60) { [weak self] url in
            self?.resumeDraining()
            onDone?(url)
        }
    }

    func resumeDraining() {
        lock.lock()
        urgentCount = max(0, urgentCount - 1)
        let parked = urgentCount == 0 ? parkedDrain : nil
        if parked != nil { parkedDrain = nil }
        let token = drainToken
        lock.unlock()

        if let parked { drain(parked, token: token) }
    }

    /// 배경 줄이 끝까지 갔다. 한 번만 알린다.
    private func reportDrainFinished() {
        lock.lock()
        guard let startedAt = drainStartedAt, let done = drainDone else {
            lock.unlock()
            return
        }
        let targets = drainTargets
        drainStartedAt = nil
        drainDone = nil
        drainTargets = []
        lock.unlock()

        let bytes = targets.reduce(Int64(0)) { $0 + fileSize(of: $1) }
        done(Date().timeIntervalSince(startedAt), bytes, targets.count)
    }

    private func drain(_ remotes: [URL], token: Int) {
        lock.lock()
        let alive = token == drainToken
        if alive { drainPending = remotes }
        lock.unlock()
        guard alive else { return }
        guard let head = remotes.first else {
            reportDrainFinished()
            return
        }

        // 급한 것이 받는 중이면 여기서 멈춰 서고, 그쪽이 끝나면 이어서 간다.
        lock.lock()
        if urgentCount > 0 {
            parkedDrain = remotes
            lock.unlock()
            return
        }
        lock.unlock()

        let rest = Array(remotes.dropFirst())
        guard !head.isFileURL, !isCached(head) else {
            drain(rest, token: token)
            return
        }
        lock.lock()
        drainURL = head
        lock.unlock()
        localURL(for: head, timeout: 120) { [weak self] _ in
            self?.lock.lock()
            if self?.drainURL == head { self?.drainURL = nil }
            self?.lock.unlock()
            self?.drain(rest, token: token)
        }
    }

    /// 기다리던 쪽들을 깨운다. 다 받았으면 로컬 URL, 실패했으면 원격 URL 을 준다.
    private func wake(_ remote: URL, with url: URL) {
        lock.lock()
        let pending = waiters.removeValue(forKey: remote) ?? []
        lock.unlock()
        guard !pending.isEmpty else { return }
        DispatchQueue.main.async { pending.forEach { $0(url) } }
    }

    /// 백그라운드로 미리 받아 둔다. 이미 있거나 받는 중이면 건너뛴다.
    /// 완료되면 `onCached` 가 메인 스레드에서 불린다(호출부가 로컬 URL 로 갈아끼울 수 있게).
    func prefetch(_ remotes: [URL], onCached: (() -> Void)? = nil) {
        for remote in remotes {
            guard !isCached(remote) else {
                // 기다리는 쪽이 등록한 직후에 다 받아진 경우. 타임아웃까지 세우지 않게 깨운다.
                wake(remote, with: fileURL(for: remote))
                continue
            }

            lock.lock()
            let alreadyRunning = inFlight.contains(remote)
            if !alreadyRunning { inFlight.insert(remote) }
            lock.unlock()
            guard !alreadyRunning else { continue }

            let destination = fileURL(for: remote)
            // 회선 속도를 재기 위한 시작 시각. 받은 바이트 ÷ 걸린 시간으로 추정한다.
            let startedAt = Date()
            let task = URLSession.shared.downloadTask(with: remote) { [weak self] tempURL, response, _ in
                guard let self else { return }
                if let tempURL,
                   let attrs = try? FileManager.default.attributesOfItem(atPath: tempURL.path),
                   let size = attrs[.size] as? Int {
                    let elapsed = Date().timeIntervalSince(startedAt)
                    Task { @MainActor in
                        NetworkQuality.shared.record(bytes: size, seconds: elapsed)
                    }
                }
                defer {
                    self.lock.lock()
                    self.inFlight.remove(remote)
                    self.inFlightTasks.removeValue(forKey: remote)
                    self.lock.unlock()
                    // 성공했으면 아래에서 이미 깨웠고 목록도 비었다. 남아 있다면 실패한
                    // 것이므로 원격 URL 로 깨워 스트리밍으로 이어 가게 한다.
                    self.wake(remote, with: remote)
                }
                guard let tempURL,
                      let http = response as? HTTPURLResponse,
                      (200..<300).contains(http.statusCode) else { return }
                // 같은 파일을 동시에 받았을 수 있으니 덮어쓰기로 정리한다.
                try? FileManager.default.removeItem(at: destination)
                guard (try? FileManager.default.moveItem(at: tempURL, to: destination)) != nil else {
                    return
                }
                self.wake(remote, with: destination)
                if let onCached {
                    DispatchQueue.main.async(execute: onCached)
                }
                self.trim()
            }
            lock.lock()
            inFlightTasks[remote] = task
            lock.unlock()
            task.resume()
        }
    }

    /// 상한을 넘은 만큼 오래 안 본 파일부터 지운다.
    ///
    /// 받은 직후에만 부르므로 평소에는 돌지 않는다. 지금 재생 중인 파일이 지워질 수 있지만
    /// AVPlayer 는 이미 열어 둔 파일 핸들로 계속 읽으므로 재생이 끊기지는 않는다.
    private func trim() {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey]
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: keys
        ) else { return }

        var entries: [(url: URL, date: Date, size: Int64)] = []
        var total: Int64 = 0
        for file in files {
            guard let values = try? file.resourceValues(forKeys: Set(keys)) else { continue }
            let size = Int64(values.fileSize ?? 0)
            let date = values.contentModificationDate ?? .distantPast
            entries.append((file, date, size))
            total += size
        }
        guard total > Self.capacity else { return }

        for entry in entries.sorted(by: { $0.date < $1.date }) {
            guard total > Self.capacity else { break }
            guard (try? FileManager.default.removeItem(at: entry.url)) != nil else { continue }
            total -= entry.size
        }
    }
}

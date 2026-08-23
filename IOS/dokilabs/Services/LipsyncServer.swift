import Foundation
import Network

/// 입 모양이 바뀌는 통화 영상을 AVPlayer 에 먹이기 위한 아주 작은 HTTP 서버.
///
/// 파이프라인이 idle 클립마다 0.5초 세그먼트 두 벌을 만들어 뒀다 — `silent/` 와
/// `talking/`. 같은 인덱스끼리 배경·몸동작이 일치하고 입만 다르므로, 소리가 나는
/// 동안만 `talking/seg-k` 를 끼우면 말하는 것처럼 보인다.
///
/// 브라우저였다면 `MediaSource` 로 세그먼트를 직접 밀어 넣으면 된다. **iOS 에는 그게
/// 없다.** 대신 AVPlayer 가 잘 다루는 HLS 를 쓰되, 재생목록을 파일이 아니라 이 서버가
/// 그때그때 만든다 — 다음 조각을 `silent` 로 줄지 `talking` 으로 줄지 여기서 정한다.
///
/// 세그먼트 본문은 CDN 으로 바로 보낸다(302). 바이트를 이 서버가 나르지 않는다.
///
/// 루프백에만 붙는다. 바깥에서 닿지 않는다.
@MainActor
final class LipsyncServer {
    static let shared = LipsyncServer()

    /// 지금 말하는 중인가. 이 값이 다음 세그먼트의 갈래를 정한다.
    var isTalking = false

    /// idle 클립 한 벌. 여러 벌을 이어 붙여 돌린다.
    private struct Ring {
        let base: URL
        let count: Int
    }

    private var listener: NWListener?
    private(set) var port: UInt16 = 0
    private var rings: [Ring] = []
    /// 전체 순번 -> (몇 번째 벌, 그 안에서 몇 번째 조각). 벌들을 차례로 이어 붙인 것.
    private var schedule: [(ring: Int, local: Int)] = []
    private var segmentSeconds = 0.5
    /// 재생을 시작한 시각. 커서를 여기서 계산한다.
    ///
    /// 요청마다 커서를 올리면 안 된다 — AVPlayer 가 재생목록을 두 번 연달아 물어보면
    /// 조각을 건너뛴다. 흐른 시간으로 계산하면 몇 번을 물어보든 같은 답이 나온다.
    private var startedAt: Date?

    private init() {}

    /// 매니페스트들을 받아 서버를 세운다. 준비되면 AVPlayer 에 물릴 URL 을 돌려준다.
    func start(manifests urls: [URL]) async -> URL? {
        var loaded: [Ring] = []
        var seconds: Double?
        for url in urls {
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let count = json["segment_count"] as? Int, count > 0
            else { continue }
            // 벌마다 조각 길이가 다르면 한 재생목록에 못 엮는다. 첫 벌 기준으로 맞춘다.
            let secs = (json["segment_seconds"] as? Double) ?? 0.5
            if let seconds, secs != seconds { continue }
            seconds = secs
            loaded.append(Ring(base: url.deletingLastPathComponent(), count: count))
        }
        AppTrace.send("매니페스트 \(urls.count)개 중 \(loaded.count)개 읽음")
        guard !loaded.isEmpty else { return nil }

        rings = loaded
        segmentSeconds = seconds ?? 0.5
        schedule = loaded.enumerated().flatMap { i, ring in
            (0..<ring.count).map { (ring: i, local: $0) }
        }
        startedAt = Date()

        preload()

        if listener == nil, await !listen() {
            AppTrace.send("로컬 서버 못 세움")
            return nil
        }
        return URL(string: "http://127.0.0.1:\(port)/live.m3u8")
    }

    func stop() {
        preloader?.cancel()
        cache.removeAll()
        dumped = 0
        anchor = nil
        listener?.cancel()
        listener = nil
        port = 0
        isTalking = false
    }

    /// 준비될 때까지 한 번만 resume 되도록 잠그는 상자.
    ///
    /// `stateUpdateHandler` 는 여러 번 불린다. 그냥 두면 continuation 을 두 번 깨워
    /// 앱이 죽는다.
    private final class Once {
        private var done = false
        func claim() -> Bool {
            if done { return false }
            done = true
            return true
        }
    }


    // MARK: - 프리로드

    /// 조각 본문. "0:silent:3" / "init-0" 같은 열쇠로 찾는다.
    private var cache: [String: Data] = [:]
    private var preloader: Task<Void, Never>?

    /// 링의 모든 조각을 미리 받아 둔다.
    ///
    /// 재생 중에 CDN 에서 당겨오면 조각 하나가 늦을 때마다 화면이 걸린다. 링은
    /// 유한하니(24조각 × 2트랙) 통화 시작할 때 통째로 받아 두면 그 뒤로는 네트워크가
    /// 재생에 끼어들지 않는다. 참조 구현도 전량(8.5MB) 프리로드한다.
    ///
    /// 다 받기 전에 요청이 오면 그때만 CDN 으로 넘긴다(302).
    private func preload() {
        preloader?.cancel()
        let rings = self.rings
        preloader = Task { [weak self] in
            var got = 0
            for (i, ring) in rings.enumerated() {
                var targets: [(String, URL)] = [
                    ("init-\(i)", ring.base.appendingPathComponent("init.mp4"))
                ]
                for track in ["silent", "talking"] {
                    for k in 0..<ring.count {
                        let name = String(format: "seg-%03d.m4s", k)
                        targets.append((
                            "\(i):\(track):\(k)",
                            ring.base.appendingPathComponent(track).appendingPathComponent(name)
                        ))
                    }
                }
                // 한 번에 6개씩. 회선을 다 먹으면 지금 나가야 할 음성과 경쟁한다.
                await withTaskGroup(of: (String, Data?).self) { group in
                    var next = 0
                    func submit() {
                        guard next < targets.count else { return }
                        let (key, url) = targets[next]
                        next += 1
                        group.addTask {
                            (key, try? await URLSession.shared.data(from: url).0)
                        }
                    }
                    for _ in 0..<6 { submit() }
                    while let (key, data) = await group.next() {
                        if let data, let self {
                            await MainActor.run { self.cache[key] = data }
                            got += 1
                        }
                        submit()
                    }
                }
            }
            AppTrace.send("프리로드 완료 \(got)조각")
        }
    }

    private func listen() async -> Bool {
        guard let listener = try? NWListener(using: .tcp, on: .any) else { return false }
        listener.newConnectionHandler = { [weak self] conn in
            conn.start(queue: .main)
            Task { @MainActor in self?.serve(conn) }
        }

        // 준비 상태를 **기다린다.**
        //
        // 예전에는 `RunLoop.current.run(until:)` 로 20ms 씩 돌며 `listener.port` 를
        // 넘겨봤다. async 함수 안에서 런루프를 돌리면 Network 프레임워크의 상태 통지가
        // 안 들어와서, 포트는 영영 nil 이고 서버는 한 번도 서지 못했다.
        // 립싱크가 처음부터 안 켜진 이유가 이것이다.
        let ready = await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            let once = Once()
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    if once.claim() { cont.resume(returning: true) }
                case .failed, .cancelled:
                    if once.claim() { cont.resume(returning: false) }
                default:
                    break
                }
            }
            listener.start(queue: .main)
        }

        guard ready, let bound = listener.port?.rawValue, bound != 0 else {
            listener.cancel()
            return false
        }
        self.listener = listener
        port = bound
        return true
    }

    private func serve(_ conn: NWConnection) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] data, _, _, _ in
            guard let self, let data, let head = String(data: data, encoding: .utf8),
                  let path = head.split(separator: " ").dropFirst().first
            else { conn.cancel(); return }
            Task { @MainActor in self.respond(conn, path: String(path)) }
        }
    }

    private var served = 0
    private var dumped = 0

    private func respond(_ conn: NWConnection, path: String) {
        served += 1
        if served % 5 == 0 || path.hasPrefix("/live.m3u8") {
            AppTrace.send("HLS \(path) talking=\(isTalking)")
        }
        if path.hasPrefix("/live.m3u8") {
            let body = playlist()
            if dumped < 2 {
                dumped += 1
                AppTrace.send("재생목록 ⟪\(body.replacingOccurrences(of: "\n", with: " | "))⟫")
            }
            send(conn, body: Data(body.utf8), type: "application/vnd.apple.mpegurl")
        } else if let key = cacheKey(for: path), let body = cache[key] {
            // 미리 받아 둔 바이트를 그대로 준다. 네트워크가 재생에 끼어들지 않는다.
            send(conn, body: body, type: "video/mp4")
        } else if let wait = holdOff(for: path), wait > 0 {
            // 아직 이 조각을 줄 때가 아니다. 잡아 둔다.
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                self.respond(conn, path: path)
            }
        } else if let target = segmentURL(for: path) {
            // 아직 안 받힌 조각. 이번만 CDN 으로 넘긴다.
            redirect(conn, to: target)
        } else {
            send(conn, body: Data(), type: "text/plain", status: "404 Not Found")
        }
    }

    /// 링을 오래 반복하는 **VOD** 재생목록.
    ///
    /// 라이브(`ENDLIST` 없는) 목록으로 만들었더니 재생이 1초에서 멈췄다. 라이브 HLS
    /// 플레이어는 목록 끝에서 3×TARGETDURATION 만큼 물러난 지점까지만 재생한다.
    /// TARGETDURATION 이 1초라 3초를 물러나는데, 우리 창은 앞으로 3초뿐이라 재생
    /// 가능 구간이 거의 남지 않았다.
    ///
    /// 링은 유한하고(24조각) 이미 통째로 받아 뒀으니 라이브일 이유가 없다. 20분치를
    /// 한 번에 적어 놓고 `ENDLIST` 로 닫는다 — 라이브 가장자리 계산이 통째로 사라진다.
    ///
    /// 대신 플레이어가 앞서 받아 두려 하므로 갈래 결정이 그만큼 앞당겨진다.
    /// 그건 `preferredForwardBufferDuration` 으로 묶는다(플레이어 쪽).
    private func playlist() -> String {
        let total = schedule.count
        guard total > 0 else { return "#EXTM3U\n" }

        let minutes = 20.0
        let count = Int(minutes * 60 / segmentSeconds)
        var lines = [
            "#EXTM3U",
            "#EXT-X-VERSION:7",
            "#EXT-X-PLAYLIST-TYPE:VOD",
            "#EXT-X-TARGETDURATION:1",
            "#EXT-X-MEDIA-SEQUENCE:0",
        ]
        // 벌마다 init.mp4 가 다르다. 경계에서 갈아 끼운다.
        var lastRing = -1
        for n in 0..<count {
            let slot = schedule[n % total]
            // 조각 안의 타임스탬프는 그 벌 안에서의 위치다. 벌이 바뀌거나 한 바퀴
            // 돌면 0 으로 되돌아가므로, 불연속을 선언하지 않으면 시간이 거꾸로 가서
            // 그 자리에서 멈춘다.
            if n > 0, slot.local == 0 { lines.append("#EXT-X-DISCONTINUITY") }
            if slot.ring != lastRing {
                lines.append("#EXT-X-MAP:URI=\"/init-\(slot.ring).mp4\"")
                lastRing = slot.ring
            }
            lines.append(String(format: "#EXTINF:%.3f,", segmentSeconds))
            lines.append("/seg-\(n)")
        }
        lines.append("#EXT-X-ENDLIST")
        return lines.joined(separator: "\n") + "\n"
    }

    /// 링 한 바퀴가 몇 초인가. 이 간격마다 **첫 프레임으로 돌아온다.**
    ///
    /// 링은 정재생 + 역재생으로 구워져 있어(파이프라인) 한 바퀴 끝이 곧 시작 자세다.
    /// 행동 클립의 첫 프레임도 같은 자세라, 이 순간에 갈아 끼우면 이음새가 안 보인다.
    var lapSeconds: TimeInterval {
        guard let first = rings.first, first.count > 0 else { return 0 }
        return Double(first.count) * segmentSeconds
    }

    /// 첫 조각을 내준 시각. 조각 n 이 화면에 뜰 시각을 여기서 계산한다.
    private var anchor: Date?

    /// 화면에 뜨기 얼마 전에 내줄 것인가.
    ///
    /// 조각이 전부 메모리에 있으면 플레이어는 마음껏 앞서 받아 간다.
    /// `preferredForwardBufferDuration` 은 최소값 힌트라 상한이 안 된다.
    /// 갈래는 **내주는 순간** 정해지므로, 멀리 내줄수록 옛날 판단이 화면에 나온다.
    /// 그래서 상한을 서버가 직접 건다.
    private static let lead: TimeInterval = 1.0

    /// 링이 멈춰 있던 만큼 기준점을 뒤로 민다.
    ///
    /// 기준점은 벽시계라, 링을 세워 둔 동안에도 계속 흐른다. 그대로 두면 다시 틀었을 때
    /// 밀린 조각이 한꺼번에 나가서 갈래 판단이 다시 멀리 앞서간다.
    func shiftAnchor(by seconds: TimeInterval) {
        guard let anchor, seconds > 0 else { return }
        self.anchor = anchor.addingTimeInterval(seconds)
    }

    /// 이 조각을 내주기까지 더 기다려야 하는 시간. 지금 줘도 되면 0.
    private func holdOff(for path: String) -> TimeInterval? {
        guard path.hasPrefix("/seg-") else { return nil }
        let digits = path.dropFirst("/seg-".count).prefix { $0.isNumber }
        guard let n = Int(digits) else { return nil }
        let now = Date()
        guard let anchor else {
            self.anchor = now
            return 0
        }
        let due = anchor.addingTimeInterval(Double(n) * segmentSeconds - Self.lead)
        return max(0, due.timeIntervalSince(now))
    }

    /// 이 요청이 캐시의 어느 칸인가.
    private func cacheKey(for path: String) -> String? {
        if path.hasPrefix("/init-") {
            let digits = path.dropFirst("/init-".count).prefix { $0.isNumber }
            return digits.isEmpty ? nil : "init-\(digits)"
        }
        guard path.hasPrefix("/seg-"), !schedule.isEmpty else { return nil }
        let digits = path.dropFirst("/seg-".count).prefix { $0.isNumber }
        guard let n = Int(digits) else { return nil }
        let slot = schedule[n % schedule.count]
        return "\(slot.ring):\(isTalking ? "talking" : "silent"):\(slot.local)"
    }

    private func segmentURL(for path: String) -> URL? {
        if path.hasPrefix("/init-") {
            let digits = path.dropFirst("/init-".count).prefix { $0.isNumber }
            guard let i = Int(digits), rings.indices.contains(i) else { return nil }
            return rings[i].base.appendingPathComponent("init.mp4")
        }
        guard path.hasPrefix("/seg-"), !schedule.isEmpty else { return nil }
        let digits = path.dropFirst("/seg-".count).prefix { $0.isNumber }
        guard let n = Int(digits) else { return nil }
        let slot = schedule[n % schedule.count]
        let track = isTalking ? "talking" : "silent"
        let name = String(format: "seg-%03d.m4s", slot.local)
        return rings[slot.ring].base.appendingPathComponent(track).appendingPathComponent(name)
    }

    private func send(_ conn: NWConnection, body: Data, type: String, status: String = "200 OK") {
        var head = "HTTP/1.1 \(status)\r\nContent-Type: \(type)\r\n"
        head += "Content-Length: \(body.count)\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"
        conn.send(content: Data(head.utf8) + body, completion: .contentProcessed { _ in conn.cancel() })
    }

    private func redirect(_ conn: NWConnection, to url: URL) {
        let head = "HTTP/1.1 302 Found\r\nLocation: \(url.absoluteString)\r\nConnection: close\r\n\r\n"
        conn.send(content: Data(head.utf8), completion: .contentProcessed { _ in conn.cancel() })
    }
}

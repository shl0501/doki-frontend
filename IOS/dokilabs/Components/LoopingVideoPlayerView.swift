import AVKit
import SwiftUI

struct LoopingVideoPlayerView: UIViewRepresentable {
    let resourceName: String
    var fileExtension: String = "mp4"
    var isPlaying: Bool = true
    var isMuted: Bool = false
    var videoGravity: AVLayerVideoGravity = .resizeAspectFill

    func makeUIView(context: Context) -> PlayerContainerView {
        PlayerContainerView(
            resourceName: resourceName,
            fileExtension: fileExtension,
            isPlaying: isPlaying,
            isMuted: isMuted,
            videoGravity: videoGravity
        )
    }

    func updateUIView(_ uiView: PlayerContainerView, context: Context) {
        uiView.setMuted(isMuted)
        uiView.setPlaying(isPlaying)
        uiView.setVideoGravity(videoGravity)
    }
}

final class PlayerContainerView: UIView {
    private var playerLooper: AVPlayerLooper?
    private let player: AVQueuePlayer
    private let playerLayer = AVPlayerLayer()

    init(
        resourceName: String,
        fileExtension: String,
        isPlaying: Bool,
        isMuted: Bool,
        videoGravity: AVLayerVideoGravity
    ) {
        let url = Bundle.main.url(forResource: resourceName, withExtension: fileExtension)
        let item = url.map { AVPlayerItem(url: $0) }
        player = AVQueuePlayer()
        super.init(frame: .zero)

        backgroundColor = .black
        playerLayer.videoGravity = videoGravity
        playerLayer.player = player
        layer.addSublayer(playerLayer)

        if let item {
            playerLooper = AVPlayerLooper(player: player, templateItem: item)
            player.isMuted = isMuted
            if isPlaying {
                player.play()
            }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        playerLayer.frame = bounds
    }

    func setPlaying(_ isPlaying: Bool) {
        if isPlaying {
            player.play()
        } else {
            player.pause()
        }
    }

    func setMuted(_ isMuted: Bool) {
        player.isMuted = isMuted
    }

    func setVideoGravity(_ gravity: AVLayerVideoGravity) {
        playerLayer.videoGravity = gravity
    }
}

struct RemoteVideoPlayerView: UIViewRepresentable {
    let videoURL: URL?
    var isPlaying: Bool = true
    var isMuted: Bool = false
    var videoGravity: AVLayerVideoGravity = .resizeAspectFill

    func makeUIView(context: Context) -> RemotePlayerContainerView {
        RemotePlayerContainerView(
            videoURL: videoURL,
            isPlaying: isPlaying,
            isMuted: isMuted,
            videoGravity: videoGravity
        )
    }

    func updateUIView(_ uiView: RemotePlayerContainerView, context: Context) {
        uiView.configure(videoURL: videoURL, isPlaying: isPlaying, isMuted: isMuted)
        uiView.setVideoGravity(videoGravity)
    }
}

final class RemotePlayerContainerView: UIView {
    private var playerLooper: AVPlayerLooper?
    private let player = AVQueuePlayer()
    private let playerLayer = AVPlayerLayer()
    private var currentURL: URL?
    // 직전 재생 상태. 대기(일시정지) → 활성 전환을 잡아내 처음부터 다시 틀기 위해 쓴다.
    private var wasPlaying = false
    /// 지금 재생 중이어야 하는지. 화면에 붙거나 크기가 잡힐 때 이 값으로 다시 세운다.
    private var shouldPlay = false

    init(
        videoURL: URL?,
        isPlaying: Bool,
        isMuted: Bool,
        videoGravity: AVLayerVideoGravity
    ) {
        super.init(frame: .zero)

        backgroundColor = .black
        playerLayer.videoGravity = videoGravity
        playerLayer.player = player
        layer.addSublayer(playerLayer)

        configure(videoURL: videoURL, isPlaying: isPlaying, isMuted: isMuted)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        playerLayer.frame = bounds
        resumeIfNeeded()
    }

    /// 화면에 붙는 순간 재생을 다시 세운다.
    ///
    /// init 에서 부르는 play() 는 뷰가 아직 윈도우에 없고 크기도 0일 때 나가서 먹지 않을 때가
    /// 있다. 그러면 사용자가 캐러셀을 건드려 updateUIView 가 한 번 더 돌기 전까지 정지해
    /// 보인다 — 카드를 눌러야만 영상이 시작되던 게 이것이다.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        resumeIfNeeded()
    }

    private func resumeIfNeeded() {
        guard shouldPlay, window != nil, bounds.width > 0, bounds.height > 0 else { return }
        if player.rate == 0 { player.play() }
    }

    /// 멈춰 있는 동안에도 아이템은 그대로 버퍼링되므로, 대기 카드를 미리 만들어 두면
    /// 활성으로 올라온 순간 네트워크 대기 없이 처음부터 재생된다.
    func configure(videoURL: URL?, isPlaying: Bool, isMuted: Bool) {
        shouldPlay = isPlaying
        if currentURL != videoURL {
            currentURL = videoURL
            playerLooper = nil
            player.removeAllItems()
            // 새 영상은 언제나 처음부터 시작한다.
            wasPlaying = false

            if let videoURL {
                let item = AVPlayerItem(url: videoURL)
                playerLooper = AVPlayerLooper(player: player, templateItem: item)
            }
        }

        player.isMuted = isMuted

        // 대기 → 활성으로 바뀌는 순간에만 되감는다. 재생 중 재호출(레이아웃 변경 등)에는
        // 손대지 않아 재생이 끊기지 않는다.
        if isPlaying, !wasPlaying {
            player.seek(to: .zero)
        }
        wasPlaying = isPlaying

        setPlaying(isPlaying)
    }

    func setPlaying(_ isPlaying: Bool) {
        if isPlaying {
            player.play()
        } else {
            player.pause()
        }
    }

    func setMuted(_ isMuted: Bool) {
        player.isMuted = isMuted
    }

    func setVideoGravity(_ gravity: AVLayerVideoGravity) {
        playerLayer.videoGravity = gravity
    }
}

// MARK: - Call session player (placeholder loop → queued response once → placeholder)

struct CallSessionQueueItem: Equatable {
    let id: UUID
    let videoURL: URL
    /// 역재생본. 지금은 쓰지 않는다(발화는 정재생만). 서버가 계속 내려주므로 자리는 남겨 둔다.
    var reverseURL: URL?
    /// 발화 길이. 값이 있으면 이 시간 동안 정재생을 유지한다 —
    /// 클립이 먼저 끝나면 처음부터 다시 틀어 시간을 채운다. nil 이면 1회만 재생.
    var speechDuration: TimeInterval?

    init(
        id: UUID,
        videoURL: URL,
        reverseURL: URL? = nil,
        speechDuration: TimeInterval? = nil
    ) {
        self.id = id
        self.videoURL = videoURL
        self.reverseURL = reverseURL
        self.speechDuration = speechDuration
    }
}

struct CallSessionVideoPlayerView: UIViewRepresentable {
    let placeholderResourceName: String
    var fileExtension: String = "mp4"
    /// 서버에서 받은 무드별 대기(idle) 영상 풀. 비어 있으면 번들 placeholder 로 폴백한다.
    var idleURLs: [URL] = []
    /// 이번 턴에 순서대로 재생할 클립(reaction -> speaking -> followup).
    @Binding var queuedResponses: [CallSessionQueueItem]
    var isMuted: Bool = false
    var videoGravity: AVLayerVideoGravity = .resizeAspectFill
    /// 영상이 아직 첫 프레임을 못 낸 순간에 대신 깔아 둘 이미지(캐릭터 프로필 사진).
    /// 이게 있으면 전환 중에도 검은 화면이 보이지 않는다.
    var posterURL: URL?
    var onResponsePlaybackStarted: ((UUID) -> Void)?
    /// 응답 시퀀스(reaction -> speaking -> followup) 재생 중인지 알린다.
    var onResponsePlayingChanged: ((Bool) -> Void)?

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> CallSessionPlayerContainerView {
        let view = CallSessionPlayerContainerView(
            placeholderResourceName: placeholderResourceName,
            fileExtension: fileExtension,
            videoGravity: videoGravity
        )
        view.setMuted(isMuted)
        view.setIdleURLs(idleURLs)
        view.setPosterURL(posterURL)
        view.onResponsePlaybackStarted = { id in
            context.coordinator.onResponsePlaybackStarted?(id)
        }
        view.onResponsePlayingChanged = { playing in
            context.coordinator.onResponsePlayingChanged?(playing)
        }
        return view
    }

    func updateUIView(_ uiView: CallSessionPlayerContainerView, context: Context) {
        context.coordinator.onResponsePlaybackStarted = onResponsePlaybackStarted
        context.coordinator.onResponsePlayingChanged = onResponsePlayingChanged
        uiView.onResponsePlaybackStarted = { id in
            context.coordinator.onResponsePlaybackStarted?(id)
        }
        uiView.onResponsePlayingChanged = { playing in
            context.coordinator.onResponsePlayingChanged?(playing)
        }

        uiView.setIdleURLs(idleURLs)
        uiView.setPosterURL(posterURL)

        if !queuedResponses.isEmpty {
            for item in queuedResponses {
                uiView.enqueueResponse(
                    id: item.id,
                    url: item.videoURL,
                    reverseURL: item.reverseURL,
                    speechDuration: item.speechDuration
                )
            }
            DispatchQueue.main.async {
                queuedResponses = []
            }
        }
        uiView.setMuted(isMuted)
        uiView.setVideoGravity(videoGravity)
        uiView.ensurePlaying()
    }

    final class Coordinator {
        var onResponsePlaybackStarted: ((UUID) -> Void)?
        var onResponsePlayingChanged: ((Bool) -> Void)?
    }
}

final class CallSessionPlayerContainerView: UIView {
    private enum Mode {
        case placeholder
        case response
    }

    private enum CrossfadeTiming {
        static let duration: TimeInterval = 1.15
    }

    /// 모든 통화 영상 재생 속도. idle·reaction·speaking·followup·action 공통.
    private enum PlaybackRate {
        static let forward: Float = 1.3
    }

    private enum PlayerSlot {
        case primary
        case overlay
    }

    // 두 슬롯 모두 큐 플레이어다. 대기 영상은 '다음 편'을 미리 큐에 넣어 두고 자동으로
    // 넘어가게 해서, 클립이 바뀌는 순간에 버퍼링 공백(검은 화면)이 생기지 않게 한다.
    private let primaryPlayer = AVQueuePlayer()
    private let overlayPlayer = AVQueuePlayer()
    // 영상 뒤에 항상 깔려 있는 정지 이미지. 플레이어가 첫 프레임을 내기 전이나
    // 아이템을 갈아끼우는 순간에 검은 화면 대신 이게 보인다.
    private let posterView = UIImageView()
    private var posterURL: URL?
    private let videoStack = UIView()
    private let primaryContainer = UIView()
    private let overlayContainer = UIView()
    private let primaryLayer = AVPlayerLayer()
    private let overlayLayer = AVPlayerLayer()
    private let placeholderURL: URL?
    private var overlayStatusObserver: NSKeyValueObservation?
    private var crossfadeLink: CADisplayLink?

    private struct QueuedResponse {
        let id: UUID
        let url: URL
        let reverseURL: URL?
        let speechDuration: TimeInterval?
    }

    private var responseQueue: [QueuedResponse] = []
    // 서버 idle 풀. 대기로 돌아갈 때마다 다음 것으로 돌려 같은 영상만 반복되지 않게 한다.
    private var idleURLs: [URL] = []
    private var idleIndex = 0
    private var mode: Mode = .placeholder {
        didSet {
            guard mode != oldValue else { return }
            onResponsePlayingChanged?(mode == .response)
        }
    }
    // 큐에 올려 둔 대기 아이템들. 종료 알림이 우리 것인지 가리는 데 쓴다.
    private var idleItems: Set<ObjectIdentifier> = []
    /// 응답이 도는 동안 미리 물려 둔 다음 대기 아이템(아이템, 슬롯, URL).
    private var preparedIdle: (item: AVPlayerItem, slot: PlayerSlot, url: URL)?
    private var currentResponseItem: AVPlayerItem?
    // 발화 왕복 상태. 반환점(정→역 전환)과 마감 시각을 들고 있는다.
    private var speechTurnaroundTimer: DispatchSourceTimer?
    private var speechEndTimer: DispatchSourceTimer?
    private var leadSlot: PlayerSlot = .primary
    private var endObserver: NSObjectProtocol?
    private var failObserver: NSObjectProtocol?
    private var isTransitioning = false
    private var hasStartedPlayback = false
    /// 첫 영상이 뜬 뒤로는 포스터를 다시 보여 주지 않는다.
    private var posterRetired = false
    var onResponsePlaybackStarted: ((UUID) -> Void)?
    var onResponsePlayingChanged: ((Bool) -> Void)?

    init(
        placeholderResourceName: String,
        fileExtension: String,
        videoGravity: AVLayerVideoGravity
    ) {
        placeholderURL = Bundle.main.url(forResource: placeholderResourceName, withExtension: fileExtension)
            ?? Bundle.main.url(forResource: placeholderResourceName, withExtension: fileExtension, subdirectory: "Resources")
        super.init(frame: .zero)

        backgroundColor = .black
        for player in [primaryPlayer, overlayPlayer] {
            player.automaticallyWaitsToMinimizeStalling = false
            // 대기 영상은 큐에 쌓인 다음 편으로 스스로 넘어간다.
            player.actionAtItemEnd = .advance
            // 통화 클립은 영상 전용이다. 음소거해 두면 오디오 렌더 파이프라인이
            // 뜨지 않아 시뮬레이터의 오디오 큐 실패(-66681)로 아이템이 버려지지 않는다.
            player.isMuted = true
        }

        posterView.contentMode = .scaleAspectFill
        posterView.clipsToBounds = true
        posterView.backgroundColor = .black
        posterView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(posterView)

        // 컨테이너는 투명하게 둔다 — 검은 배경이면 포스터를 가려 버린다.
        videoStack.backgroundColor = .clear
        addSubview(videoStack)

        primaryContainer.backgroundColor = .clear
        overlayContainer.backgroundColor = .clear
        overlayContainer.alpha = 0
        videoStack.addSubview(primaryContainer)
        videoStack.addSubview(overlayContainer)

        primaryLayer.videoGravity = videoGravity
        overlayLayer.videoGravity = videoGravity
        primaryLayer.player = primaryPlayer
        overlayLayer.player = overlayPlayer
        primaryContainer.layer.addSublayer(primaryLayer)
        overlayContainer.layer.addSublayer(overlayLayer)

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            self?.handleItemFinished(notification.object as? AVPlayerItem)
        }

        // 재생 실패도 '끝'으로 취급한다. 이걸 안 받으면 아이템이 제거된 채 아무도 다음으로
        // 넘기지 않아 통화가 그대로 멈춘다(오디오 큐 실패 등으로 실제로 발생했다).
        failObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            self?.handleItemFinished(notification.object as? AVPlayerItem)
        }
    }

    /// 아이템이 끝났거나 실패했을 때의 공통 처리.
    private func handleItemFinished(_ item: AVPlayerItem?) {
        guard let item else { return }

        // 교차가 도는 중에는 아무것도 하지 않는다.
        //
        // 나가는 영상을 미리 멈추지 않게 바꾸면서(화면이 얼어붙던 문제) 전환 도중에 그
        // 영상이 끝까지 가 종료 알림을 낼 수 있게 됐다. 그대로 두면 여기서 다음 전환을
        // 요청하는데, crossfade 는 isTransitioning 가드에 걸려 실제 전환 없이 onCommitted
        // 만 실행한다 — mode 와 currentResponseItem 이 어긋나 그 뒤로 큐가 영영 안 돈다.
        //
        // 지금 도는 교차가 끝나면 onCommitted 가 상태를 바로잡으므로 여기서는 흘려보낸다.
        guard !isTransitioning else {
            idleItems.remove(ObjectIdentifier(item))
            return
        }

        if idleItems.remove(ObjectIdentifier(item)) != nil {
            // 대기 영상 한 편이 끝났다. 큐에 넣어 둔 다음 편으로 이미 넘어갔으므로
            // 여기서는 그 다음 편을 채워 넣고 배속만 다시 건다.
            guard mode == .placeholder else { return }
            topUpIdleQueue()
            // 아이템이 실패로 제거됐으면 큐가 비어 재생이 멈출 수 있어 다시 세운다.
            if activeQueuePlayer.currentItem == nil {
                startIdleLoop()
            } else {
                activeQueuePlayer.rate = PlaybackRate.forward
            }
            return
        }

        guard mode == .response, item === currentResponseItem else { return }

        // 발화 시간을 채우는 중이면 같은 클립을 처음부터 다시 정재생한다.
        // 넘어가는 시점은 마감 타이머가 정한다.
        if speechEndTimer != nil {
            activeQueuePlayer.seek(to: .zero) { [weak self] _ in
                guard let self, self.mode == .response else { return }
                self.activeQueuePlayer.rate = PlaybackRate.forward
            }
            return
        }

        // 큐가 남아 있으면 대기로 돌아가지 않고 다음 클립으로 바로 잇는다
        // (reaction -> speaking -> followup 이 끊기지 않게).
        if !responseQueue.isEmpty {
            playResponse(responseQueue.removeFirst())
        } else {
            startPlaceholder(animated: true)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        if let failObserver {
            NotificationCenter.default.removeObserver(failObserver)
        }
        overlayStatusObserver?.invalidate()
        crossfadeLink?.invalidate()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        if !hasStartedPlayback, placeholderURL != nil || !idleURLs.isEmpty {
            hasStartedPlayback = true
            startPlaceholderLooper()
        } else {
            resumePlaybackIfNeeded()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        posterView.frame = bounds
        videoStack.frame = bounds
        primaryContainer.frame = videoStack.bounds
        overlayContainer.frame = videoStack.bounds
        primaryLayer.frame = primaryContainer.bounds
        overlayLayer.frame = overlayContainer.bounds
        resumePlaybackIfNeeded()
    }

    /// 대기 중이면 곧바로 재생을 시작한다. 대기 영상이 왕복 한 바퀴를 마칠 때까지
    /// 기다리면 응답이 눈에 띄게 늦어진다.
    func enqueueResponse(
        id: UUID, url: URL, reverseURL: URL? = nil, speechDuration: TimeInterval? = nil
    ) {
        responseQueue.append(
            QueuedResponse(id: id, url: url, reverseURL: reverseURL, speechDuration: speechDuration)
        )
        if mode == .placeholder, !isTransitioning, !responseQueue.isEmpty {
            playResponse(responseQueue.removeFirst())
        }
    }

    /// 서버 idle 풀 갱신. 재생 중인 영상은 건드리지 않고 다음에 대기로 돌아갈 때부터 적용된다.
    /// 아직 번들 placeholder 로 돌고 있었다면 즉시 서버 영상으로 바꾼다.
    /// 포스터 이미지를 내려받아 깔아 둔다. 같은 URL 이면 다시 받지 않는다.
    /// 첫 영상이 화면에 뜨면 포스터를 영구히 내린다.
    ///
    /// 포스터는 두 영상 레이어 뒤에 깔려 있어서, 전환 중 두 레이어가 잠깐이라도 비면
    /// 그대로 드러난다. 그런데 이 사진은 프로필 사진이라 통화 중인 단계와 의상·장소가
    /// 달라서, 잠깐 비쳐도 "다른 단계 영상이 끼어들었다"로 보인다. 통화가 시작된 뒤에는
    /// 검은 화면이 차라리 낫다.
    private func retirePoster() {
        guard !posterRetired else { return }
        posterRetired = true
        posterView.image = nil
        posterView.isHidden = true
    }

    func setPosterURL(_ url: URL?) {
        guard !posterRetired else { return }
        guard posterURL != url else { return }
        posterURL = url
        guard let url else {
            posterView.image = nil
            return
        }
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let data, let image = UIImage(data: data) else { return }
            DispatchQueue.main.async {
                guard let self, self.posterURL == url else { return }
                self.posterView.image = image
            }
        }.resume()
    }

    func setIdleURLs(_ urls: [URL]) {
        guard urls != idleURLs else { return }
        let hadNone = idleURLs.isEmpty
        idleURLs = urls
        idleIndex = 0
        if hadNone, !urls.isEmpty, mode == .placeholder, !isTransitioning {
            startIdleLoop()
        }
    }

    /// 다음에 루프할 대기 영상. 서버 풀이 있으면 순서대로 돌리고, 없으면 번들 placeholder.
    private func nextIdleURL() -> URL? {
        guard !idleURLs.isEmpty else { return placeholderURL }
        let url = idleURLs[idleIndex % idleURLs.count]
        idleIndex = (idleIndex + 1) % idleURLs.count
        return url
    }

    /// 통화 클립은 영상 전용이라 항상 음소거를 유지한다. 음성은 별도 TTS 플레이어가 낸다.
    func setMuted(_ isMuted: Bool) {}

    func setVideoGravity(_ gravity: AVLayerVideoGravity) {
        primaryLayer.videoGravity = gravity
        overlayLayer.videoGravity = gravity
    }

    func ensurePlaying() {
        resumePlaybackIfNeeded()
    }

    private var activePlayer: AVPlayer { activeQueuePlayer }

    private var activeQueuePlayer: AVQueuePlayer { player(for: leadSlot) }

    private func player(for slot: PlayerSlot) -> AVQueuePlayer {
        slot == .primary ? primaryPlayer : overlayPlayer
    }

    private func incomingSlot() -> PlayerSlot {
        leadSlot == .primary ? .overlay : .primary
    }

    private func runCrossfadeAnimation(
        onFrame: @escaping (CGFloat) -> Void,
        completion: @escaping () -> Void
    ) {
        crossfadeLink?.invalidate()
        let startTime = CACurrentMediaTime()

        let link = CADisplayLink(target: BlockTarget { [weak self] in
            guard let self else { return }
            let elapsed = CACurrentMediaTime() - startTime
            let progress = min(1, elapsed / CrossfadeTiming.duration)
            let eased = progress * progress * (3 - 2 * progress)

            onFrame(eased)

            if progress >= 1 {
                self.crossfadeLink?.invalidate()
                self.crossfadeLink = nil
                completion()
            }
        }, selector: #selector(BlockTarget.invoke))
        crossfadeLink = link
        link.add(to: .main, forMode: .common)
    }

    private func startPlaceholderLooper() {
        startIdleLoop()
    }

    /// 대기 재생을 primary 슬롯에서 새로 시작한다(앱 진입·풀 교체 시).
    private func startIdleLoop() {
        mode = .placeholder
        leadSlot = .primary
        overlayPlayer.pause()
        overlayPlayer.removeAllItems()
        primaryLayer.player = primaryPlayer
        overlayLayer.player = overlayPlayer
        primaryContainer.alpha = 1
        overlayContainer.alpha = 0
        primaryPlayer.removeAllItems()
        idleItems.removeAll()

        topUpIdleQueue()
        primaryPlayer.rate = PlaybackRate.forward
    }

    /// 재생 중인 편 뒤로 다음 1편을 항상 미리 넣어 둔다. AVQueuePlayer 가 미리 버퍼링하므로
    /// 클립이 넘어갈 때 네트워크를 기다리지 않는다(= 검은 화면이 안 뜬다).
    private func topUpIdleQueue() {
        let player = activeQueuePlayer
        while player.items().count < 2, let next = nextIdleURL() {
            let item = AVPlayerItem(url: next)
            item.preferredForwardBufferDuration = 0
            guard player.canInsert(item, after: nil) else { break }
            player.insert(item, after: nil)
            idleItems.insert(ObjectIdentifier(item))
        }
    }

    /// 응답 영상이 도는 동안 다음 대기 영상을 미리 만들어 반대 슬롯에 물려 둔다.
    ///
    /// 이게 없으면 응답이 끝난 *뒤에야* 대기 아이템을 만들기 시작한다. 그 사이 두 플레이어
    /// 모두 아무것도 안 물고 있어서 뒤에 깔린 포스터 사진이 그대로 비친다 — 통화 중에
    /// 갑자기 다른 옷차림의 정지 사진이 1초쯤 뜨던 게 이것이다.
    private func prepareNextIdle() {
        guard let url = nextIdleURL() else { return }
        let slot = incomingSlot()
        let player = player(for: slot)
        let item = AVPlayerItem(url: url)
        item.preferredForwardBufferDuration = 0
        player.removeAllItems()
        player.insert(item, after: nil)
        player.pause()
        preparedIdle = (item, slot, url)
    }

    private func startPlaceholder(animated: Bool) {
        // 미리 물려 둔 게 있으면 그걸 쓴다(이미 버퍼링돼 있어 전환이 즉시 일어난다).
        let prepared = preparedIdle
        preparedIdle = nil

        guard let idleURL = prepared?.url ?? nextIdleURL() else { return }

        if animated {
            // 크로스페이드로 들어온 편을 그대로 이어서 재생한다. 예전처럼 primary 에서
            // 다시 만들지 않는다 — 그 재생성이 검은 화면과 처음부터 되감김의 원인이었다.
            crossfade(to: idleURL, prepared: prepared?.item, onIncomingPlaying: nil) { [weak self] in
                guard let self else { return }
                self.mode = .placeholder
                self.currentResponseItem = nil
                if let item = self.activeQueuePlayer.currentItem {
                    self.idleItems.insert(ObjectIdentifier(item))
                }
                self.topUpIdleQueue()
            }
        } else {
            startIdleLoop()
        }
    }

    private func playResponse(_ item: QueuedResponse) {
        crossfade(to: item.url, onIncomingPlaying: { [weak self] in
            self?.onResponsePlaybackStarted?(item.id)
        }) { [weak self] in
            guard let self else { return }
            self.mode = .response
            self.currentResponseItem = self.activeQueuePlayer.currentItem
            // 응답은 다음 편이 큐에 없다. .advance 로 두면 끝나는 순간 아이템이 빠져
            // 레이어가 비고 뒤에 깔린 포스터 사진이 드러난다 — .pause 로 마지막 프레임을
            // 붙잡아 두면 교차가 끝날 때까지 화면이 이어진다.
            self.activeQueuePlayer.actionAtItemEnd = .pause
            if let duration = item.speechDuration, duration > 0.4 {
                self.startSpeechHold(duration: duration)
            }
            // 이 응답이 끝나면 대기로 돌아간다. 지금부터 다음 대기 영상을 물려 두면
            // 끝나는 순간 기다림 없이 넘어간다. 큐에 다음 응답이 남아 있어도 손해가
            // 없다 — 그때는 준비해 둔 걸 안 쓰고 다음 응답으로 바로 잇는다.
            self.prepareNextIdle()
        }
    }

    /// 발화 길이 동안 정재생만 한다. 클립이 먼저 끝나면 처음부터 다시 틀어 시간을 채우고,
    /// 발화가 끝나는 시점에 다음 클립으로 넘긴다. (역재생은 쓰지 않는다)
    private func startSpeechHold(duration: TimeInterval) {
        cancelSpeechTimers()

        let end = DispatchSource.makeTimerSource(queue: .main)
        end.schedule(deadline: .now() + duration)
        end.setEventHandler { [weak self] in
            guard let self, self.mode == .response else { return }
            self.cancelSpeechTimers()
            if !self.responseQueue.isEmpty {
                self.playResponse(self.responseQueue.removeFirst())
            } else {
                self.startPlaceholder(animated: true)
            }
        }
        end.resume()
        speechEndTimer = end
    }

    private func cancelSpeechTimers() {
        speechTurnaroundTimer?.cancel()
        speechTurnaroundTimer = nil
        speechEndTimer?.cancel()
        speechEndTimer = nil
    }

    private func crossfade(
        to url: URL,
        prepared: AVPlayerItem? = nil,
        onIncomingPlaying: (() -> Void)?,
        onCommitted: @escaping () -> Void
    ) {
        guard !isTransitioning else {
            onCommitted()
            return
        }

        isTransitioning = true

        let outgoing = activePlayer
        let incomingSlot = incomingSlot()
        let incoming = player(for: incomingSlot)

        // 나가는 영상은 멈추지 않는다. 들어올 아이템이 readyToPlay 가 될 때까지 최대 8초를
        // 기다릴 수 있는데, 여기서 pause 하면 그동안 마지막 프레임에 화면이 얼어붙는다
        // (발화 → 대기 전환에서 끊겨 보이던 원인). 교차가 시작될 때 알파로 덮으면 되고,
        // 다 덮은 뒤 commit 단계에서 멈춘다.

        primaryLayer.player = outgoing
        overlayLayer.player = incoming
        primaryContainer.alpha = 1
        overlayContainer.alpha = 0

        // 미리 물려 둔 아이템이 이 슬롯 큐에 그대로 있으면 재사용한다. 다시 만들면
        // 버퍼링을 처음부터 하게 돼서 미리 준비한 의미가 없어진다.
        let item: AVPlayerItem
        if let prepared, incoming.items().first === prepared {
            item = prepared
        } else {
            item = AVPlayerItem(url: url)
            item.preferredForwardBufferDuration = 0
            incoming.removeAllItems()
            incoming.insert(item, after: nil)
        }

        let beginCrossfade = { [weak self] in
            guard let self else { return }
            self.overlayStatusObserver?.invalidate()
            self.overlayStatusObserver = nil

            incoming.seek(to: .zero) { _ in
                // 대기 큐는 다음 편으로 스스로 넘어가야 하므로 이 슬롯은 .advance 로 되돌린다
                // (응답을 틀 때 .pause 로 바꿔 뒀다).
                incoming.actionAtItemEnd = .advance
                incoming.rate = PlaybackRate.forward
                self.retirePoster()
                onIncomingPlaying?()

                let commit = {
                    self.leadSlot = incomingSlot
                    self.primaryLayer.player = incoming
                    self.overlayLayer.player = outgoing
                    self.primaryContainer.alpha = 1
                    self.overlayContainer.alpha = 0
                    outgoing.pause()
                    onCommitted()
                    self.isTransitioning = false
                }

                // 나가는 쪽이 보여 줄 게 없으면(아이템이 끝나 빠졌다) 교차할 대상이 없다.
                // 그 상태로 1.15초를 페이드하면 그동안 포스터 사진이 그대로 노출된다.
                // 이럴 땐 바로 갈아끼운다.
                guard outgoing.currentItem != nil else {
                    self.overlayContainer.alpha = 1
                    self.primaryContainer.alpha = 0
                    commit()
                    return
                }

                // 알파 교차만 한다(회색 틴트·모자이크 없음).
                self.runCrossfadeAnimation { progress in
                    self.overlayContainer.alpha = progress
                    self.primaryContainer.alpha = 1 - progress
                } completion: {
                    // 완전히 덮은 뒤에 멈춘다. 교차 전에 멈추면 화면이 얼어붙는다.
                    commit()
                }
            }
        }

        if item.status == .readyToPlay {
            beginCrossfade()
            return
        }

        // .initial 을 함께 준다 — 관찰자를 붙이기 직전에 이미 준비가 끝났으면 [.new] 만으로는
        // 콜백이 오지 않아 isTransitioning 이 영영 풀리지 않고 응답 재생이 멈춰 버린다.
        overlayStatusObserver?.invalidate()
        overlayStatusObserver = item.observe(
            \.status, options: [.initial, .new]
        ) { [weak self] observed, _ in
            guard let self else { return }
            switch observed.status {
            case .readyToPlay:
                DispatchQueue.main.async { beginCrossfade() }
            case .failed:
                // 이 클립은 포기하고 다음 것으로 넘어갈 수 있게 잠금을 푼다.
                DispatchQueue.main.async {
                    self.overlayStatusObserver?.invalidate()
                    self.overlayStatusObserver = nil
                    self.isTransitioning = false
                    self.drainResponseQueueOrIdle()
                }
            default:
                break
            }
        }

        // 준비도 실패도 아닌 채로 멈춰 있는 경우(네트워크 지연 등)를 대비한 안전장치.
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
            guard let self, self.isTransitioning, item.status != .readyToPlay else { return }
            self.overlayStatusObserver?.invalidate()
            self.overlayStatusObserver = nil
            self.isTransitioning = false
            self.drainResponseQueueOrIdle()
        }
    }

    /// 전환이 실패했을 때 큐에 남은 응답을 이어서 시도하고, 없으면 대기로 돌아간다.
    private func drainResponseQueueOrIdle() {
        if !responseQueue.isEmpty {
            playResponse(responseQueue.removeFirst())
        } else if mode == .response {
            startPlaceholder(animated: true)
        }
    }

    private func resumePlaybackIfNeeded() {
        guard window != nil, bounds.width > 0, bounds.height > 0 else { return }
        if activePlayer.currentItem != nil, activePlayer.rate == 0, !isTransitioning {
            activePlayer.rate = PlaybackRate.forward
        }
    }
}

private final class BlockTarget: NSObject {
    private let block: () -> Void

    init(_ block: @escaping () -> Void) {
        self.block = block
    }

    @objc func invoke() {
        block()
    }
}

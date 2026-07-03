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
    }

    func configure(videoURL: URL?, isPlaying: Bool, isMuted: Bool) {
        if currentURL != videoURL {
            currentURL = videoURL
            playerLooper = nil
            player.removeAllItems()

            if let videoURL {
                let item = AVPlayerItem(url: videoURL)
                playerLooper = AVPlayerLooper(player: player, templateItem: item)
            }
        }

        player.isMuted = isMuted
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
}

struct CallSessionVideoPlayerView: UIViewRepresentable {
    let placeholderResourceName: String
    var fileExtension: String = "mp4"
    @Binding var queuedResponse: CallSessionQueueItem?
    var isMuted: Bool = false
    var videoGravity: AVLayerVideoGravity = .resizeAspectFill
    var onResponsePlaybackStarted: ((UUID) -> Void)?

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
        view.onResponsePlaybackStarted = { id in
            context.coordinator.onResponsePlaybackStarted?(id)
        }
        return view
    }

    func updateUIView(_ uiView: CallSessionPlayerContainerView, context: Context) {
        context.coordinator.onResponsePlaybackStarted = onResponsePlaybackStarted
        uiView.onResponsePlaybackStarted = { id in
            context.coordinator.onResponsePlaybackStarted?(id)
        }

        if let item = queuedResponse {
            uiView.enqueueResponse(id: item.id, url: item.videoURL)
            DispatchQueue.main.async {
                queuedResponse = nil
            }
        }
        uiView.setMuted(isMuted)
        uiView.setVideoGravity(videoGravity)
        uiView.ensurePlaying()
    }

    final class Coordinator {
        var onResponsePlaybackStarted: ((UUID) -> Void)?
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

    private enum MosaicLevel {
        static let peak: CGFloat = 1.0
    }

    private enum PlayerSlot {
        case primary
        case overlay
    }

    private let primaryPlayer = AVQueuePlayer()
    private let overlayPlayer = AVPlayer()
    private var placeholderLooper: AVPlayerLooper?
    private let videoStack = UIView()
    private let primaryContainer = UIView()
    private let overlayContainer = UIView()
    private let primaryLayer = AVPlayerLayer()
    private let overlayLayer = AVPlayerLayer()
    private let grayMosaicVeil = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterialDark))
    private let grayTint = UIView()
    private let placeholderURL: URL?
    private var overlayStatusObserver: NSKeyValueObservation?
    private var crossfadeLink: CADisplayLink?

    private struct QueuedResponse {
        let id: UUID
        let url: URL
    }

    private var responseQueue: [QueuedResponse] = []
    private var mode: Mode = .placeholder
    private var leadSlot: PlayerSlot = .primary
    private var endObserver: NSObjectProtocol?
    private var loopEndObserver: Any?
    private var isTransitioning = false
    private var hasStartedPlayback = false
    var onResponsePlaybackStarted: ((UUID) -> Void)?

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
            player.actionAtItemEnd = .pause
        }

        videoStack.backgroundColor = .black
        addSubview(videoStack)

        primaryContainer.backgroundColor = .black
        overlayContainer.backgroundColor = .black
        overlayContainer.alpha = 0
        videoStack.addSubview(primaryContainer)
        videoStack.addSubview(overlayContainer)

        primaryLayer.videoGravity = videoGravity
        overlayLayer.videoGravity = videoGravity
        primaryLayer.player = primaryPlayer
        overlayLayer.player = overlayPlayer
        primaryContainer.layer.addSublayer(primaryLayer)
        overlayContainer.layer.addSublayer(overlayLayer)

        grayTint.isUserInteractionEnabled = false
        grayTint.backgroundColor = UIColor(white: 0.52, alpha: 1)
        grayTint.isHidden = true
        grayTint.alpha = 0
        grayTint.autoresizingMask = [.flexibleWidth, .flexibleHeight]

        grayMosaicVeil.isUserInteractionEnabled = false
        grayMosaicVeil.isHidden = true
        grayMosaicVeil.alpha = 0
        grayMosaicVeil.autoresizingMask = [.flexibleWidth, .flexibleHeight]

        addSubview(grayMosaicVeil)
        addSubview(grayTint)

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self,
                  let item = notification.object as? AVPlayerItem,
                  item === self.activePlayer.currentItem,
                  self.mode == .response else { return }
            self.startPlaceholder(animated: true)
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
        overlayStatusObserver?.invalidate()
        removeLoopEndObserver()
        crossfadeLink?.invalidate()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        if !hasStartedPlayback, placeholderURL != nil {
            hasStartedPlayback = true
            startPlaceholderLooper()
        } else {
            resumePlaybackIfNeeded()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        videoStack.frame = bounds
        primaryContainer.frame = videoStack.bounds
        overlayContainer.frame = videoStack.bounds
        primaryLayer.frame = primaryContainer.bounds
        overlayLayer.frame = overlayContainer.bounds
        grayMosaicVeil.frame = bounds
        grayTint.frame = bounds
        resumePlaybackIfNeeded()
    }

    func enqueueResponse(id: UUID, url: URL) {
        responseQueue.append(QueuedResponse(id: id, url: url))
        refreshLoopEndObserver()
    }

    func setMuted(_ isMuted: Bool) {
        primaryPlayer.isMuted = isMuted
        overlayPlayer.isMuted = isMuted
    }

    func setVideoGravity(_ gravity: AVLayerVideoGravity) {
        primaryLayer.videoGravity = gravity
        overlayLayer.videoGravity = gravity
    }

    func ensurePlaying() {
        resumePlaybackIfNeeded()
    }

    private var activePlayer: AVPlayer {
        player(for: leadSlot)
    }

    private func player(for slot: PlayerSlot) -> AVPlayer {
        slot == .primary ? primaryPlayer : overlayPlayer
    }

    private func incomingSlot() -> PlayerSlot {
        leadSlot == .primary ? .overlay : .primary
    }

    private func resetGrayMosaic() {
        videoStack.layer.shouldRasterize = false
        videoStack.layer.rasterizationScale = UIScreen.main.scale
        grayMosaicVeil.isHidden = true
        grayTint.isHidden = true
        grayMosaicVeil.alpha = 0
        grayTint.alpha = 0
    }

    /// 교차 중간(0.5)에서 최대 — sin 곡선으로 교차 지점에 회색 모자이크
    private func applyGrayMosaic(progress: CGFloat) {
        let blend = min(max(progress, 0), 1)
        let mosaic = sin(blend * .pi) * MosaicLevel.peak

        guard mosaic > 0.02 else {
            resetGrayMosaic()
            return
        }

        grayMosaicVeil.isHidden = false
        grayTint.isHidden = false

        let blockiness = mosaic * 0.42
        videoStack.layer.shouldRasterize = true
        videoStack.layer.rasterizationScale = max(0.18, 0.92 - blockiness)
        videoStack.layer.magnificationFilter = .nearest
        videoStack.layer.minificationFilter = .nearest

        grayMosaicVeil.alpha = mosaic * 0.22
        grayTint.alpha = mosaic * 0.38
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
        guard let placeholderURL else { return }
        mode = .placeholder
        leadSlot = .primary
        placeholderLooper = nil
        overlayPlayer.pause()
        overlayPlayer.replaceCurrentItem(with: nil)
        primaryLayer.player = primaryPlayer
        overlayLayer.player = overlayPlayer
        primaryContainer.alpha = 1
        overlayContainer.alpha = 0
        resetGrayMosaic()
        primaryPlayer.removeAllItems()
        let item = AVPlayerItem(url: placeholderURL)
        placeholderLooper = AVPlayerLooper(player: primaryPlayer, templateItem: item)
        primaryPlayer.play()
        refreshLoopEndObserver()
    }

    private func startPlaceholder(animated: Bool) {
        guard let placeholderURL else { return }

        if animated {
            crossfade(to: placeholderURL, onIncomingPlaying: nil) { [weak self] in
                self?.startPlaceholderLooper()
            }
        } else {
            startPlaceholderLooper()
        }
    }

    private func playResponse(_ item: QueuedResponse) {
        removeLoopEndObserver()
        crossfade(to: item.url, onIncomingPlaying: { [weak self] in
            self?.onResponsePlaybackStarted?(item.id)
        }) { [weak self] in
            guard let self else { return }
            self.mode = .response
            self.placeholderLooper = nil
        }
    }

    private func crossfade(
        to url: URL,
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

        outgoing.pause()

        primaryLayer.player = outgoing
        overlayLayer.player = incoming
        primaryContainer.alpha = 1
        overlayContainer.alpha = 0

        let item = AVPlayerItem(url: url)
        incoming.replaceCurrentItem(with: item)

        let beginCrossfade = { [weak self] in
            guard let self else { return }
            self.overlayStatusObserver?.invalidate()
            self.overlayStatusObserver = nil

            incoming.seek(to: .zero) { _ in
                incoming.play()
                onIncomingPlaying?()

                self.runCrossfadeAnimation { progress in
                    self.overlayContainer.alpha = progress
                    self.primaryContainer.alpha = 1 - progress
                    self.applyGrayMosaic(progress: progress)
                } completion: {
                    self.leadSlot = incomingSlot
                    self.primaryLayer.player = incoming
                    self.overlayLayer.player = outgoing
                    self.primaryContainer.alpha = 1
                    self.overlayContainer.alpha = 0
                    self.resetGrayMosaic()

                    onCommitted()
                    self.isTransitioning = false
                }
            }
        }

        if item.status == .readyToPlay {
            beginCrossfade()
            return
        }

        overlayStatusObserver?.invalidate()
        overlayStatusObserver = item.observe(\.status, options: [.new]) { [weak self] observed, _ in
            guard observed.status == .readyToPlay else {
                if observed.status == .failed {
                    self?.isTransitioning = false
                }
                return
            }
            DispatchQueue.main.async {
                beginCrossfade()
            }
        }
    }

    private func resumePlaybackIfNeeded() {
        guard window != nil, bounds.width > 0, bounds.height > 0 else { return }
        if activePlayer.currentItem != nil, activePlayer.rate == 0, !isTransitioning {
            activePlayer.play()
        }
    }

    private func refreshLoopEndObserver() {
        removeLoopEndObserver()
        guard mode == .placeholder, !responseQueue.isEmpty else { return }

        loopEndObserver = primaryPlayer.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.1, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            guard let self,
                  self.mode == .placeholder,
                  let next = self.responseQueue.first else { return }

            let duration = self.primaryPlayer.currentItem?.duration.seconds ?? 0
            guard duration.isFinite, duration > 0.5, time.seconds >= duration - 0.2 else { return }

            self.responseQueue.removeFirst()
            self.removeLoopEndObserver()
            self.playResponse(next)
        }
    }

    private func removeLoopEndObserver() {
        if let loopEndObserver {
            primaryPlayer.removeTimeObserver(loopEndObserver)
            self.loopEndObserver = nil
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

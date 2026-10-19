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
    /// 이 영상이 지금 '보고 있는 것'인지. 벗어났다 돌아오면 처음부터 다시 튼다.
    var isPlaying: Bool = true
    /// 사용자가 눌러서 멈춘 상태. 풀면 **멈춘 자리에서 이어서** 튼다.
    ///
    /// 화면을 벗어난 것과 손으로 멈춘 것을 한 값으로 합쳐 두면 안 된다. 합치면 탭으로
    /// 멈췄다 다시 트는 것도 '새로 보러 온 것'으로 읽혀서 처음으로 되감긴다.
    var isPaused: Bool = false
    var isMuted: Bool = false
    var videoGravity: AVLayerVideoGravity = .resizeAspectFill
    /// 재생 진행 상황(현재 시각, 전체 길이)을 밖으로 알린다. 플레이바가 이 값을 그린다.
    var onProgress: ((TimeInterval, TimeInterval) -> Void)? = nil
    /// AVPlayerLayer에 첫 영상 프레임이 준비됐는지. 재생 시간과 구분한다.
    var onReadyForDisplay: ((Bool) -> Void)? = nil
    var onPlaybackFailure: (() -> Void)? = nil
    /// 이 영상에 소리가 들어 있는가. 무음 영상에서 음소거 버튼을 눕히는 데 쓴다.
    var onAudioAvailability: ((Bool) -> Void)? = nil
    /// 밖에서 구간 이동을 걸 때 쓰는 손잡이. 화면이 슬라이더를 놓는 순간 부른다.
    var seeker: PlayerSeeker? = nil
    /// 앞부분만 받아 두고 나머지를 이어받는 캐시를 거칠지. 쇼츠에서만 켠다.
    var useStreamingCache: Bool = false
    /// 영상 비율을 보고 꽉 채울지 전부 보여 줄지 스스로 정할지.
    ///
    /// 쇼츠는 세로 영상을 전제로 화면을 꽉 채우는데, 정사각이나 가로 영상이 섞이면
    /// 그 방식으로는 얼굴까지 잘려 나간다. 켜면 세로가 아닌 영상만 통째로 보여 준다.
    /// 켤 때는 `videoGravity` 를 무시한다 — 두 값이 싸우면 화면이 깜빡인다.
    var adaptiveGravity: Bool = false

    func makeUIView(context: Context) -> RemotePlayerContainerView {
        let view = RemotePlayerContainerView(
            videoURL: videoURL,
            isPlaying: isPlaying,
            isPaused: isPaused,
            isMuted: isMuted,
            videoGravity: videoGravity,
            useStreamingCache: useStreamingCache,
            adaptiveGravity: adaptiveGravity
        )
        view.onProgress = onProgress
        view.onReadyForDisplay = onReadyForDisplay
        view.onPlaybackFailure = onPlaybackFailure
        view.onAudioAvailability = onAudioAvailability
        seeker?.bind(view)
        return view
    }

    func updateUIView(_ uiView: RemotePlayerContainerView, context: Context) {
        uiView.onProgress = onProgress
        uiView.onReadyForDisplay = onReadyForDisplay
        uiView.onPlaybackFailure = onPlaybackFailure
        uiView.onAudioAvailability = onAudioAvailability
        seeker?.bind(uiView)
        uiView.configure(videoURL: videoURL, isPlaying: isPlaying, isPaused: isPaused, isMuted: isMuted)
        uiView.setVideoGravity(videoGravity)
    }
}

/// 화면이 재생기에 구간 이동을 거는 손잡이.
///
/// SwiftUI 뷰는 매번 새로 만들어지므로 재생기를 직접 붙들 수 없다. 이 객체를 하나 두고
/// 재생기가 자기를 등록해 두면, 화면은 이 객체를 통해 `seek` 을 부른다.
@MainActor
final class PlayerSeeker {
    private weak var view: RemotePlayerContainerView?

    func bind(_ view: RemotePlayerContainerView) { self.view = view }

    func seek(to seconds: TimeInterval) { view?.seek(to: seconds) }
    func beginScrub() { view?.beginScrub() }
    func resumeAfterScrub() { view?.resumeAfterScrub() }
}

final class RemotePlayerContainerView: UIView {
    private var playerLooper: AVPlayerLooper?
    private let player = AVQueuePlayer()
    private let playerLayer = AVPlayerLayer()
    /// 지금 틀고 있는 파일의 주소(원격일 수도, 받아 둔 로컬 파일일 수도 있다).
    private var currentURL: URL?
    /// SwiftUI 가 넘겨준 원본 주소. 영상이 바뀌었는지는 **이 값으로만** 판단한다.
    private var sourceURL: URL?
    // 직전 재생 상태. 대기(일시정지) → 활성 전환을 잡아내 처음부터 다시 틀기 위해 쓴다.
    private var wasPlaying = false
    /// 지금 재생 중이어야 하는지. 화면에 붙거나 크기가 잡힐 때 이 값으로 다시 세운다.
    private var shouldPlay = false
    /// 손으로 멈춘 상태인지. 직전 값과 비교해 '멈춤 → 재개'를 잡아낸다.
    private var wasPaused = false
    /// 멈출 때의 재생 위치. 재개했는데 처음으로 돌아가 있으면 이 자리로 되돌린다.
    private var pausedAt: CMTime?
    /// 진행 상황을 알리는 통로와 그 관찰자.
    var onProgress: ((TimeInterval, TimeInterval) -> Void)?
    var onReadyForDisplay: ((Bool) -> Void)? {
        didSet { if onReadyForDisplay != nil { reportDisplayReadiness() } }
    }
    var onPlaybackFailure: (() -> Void)? {
        didSet { if onPlaybackFailure != nil { reportPlaybackFailure() } }
    }
    private var displayObservation: NSKeyValueObservation?
    private var failureObservation: NSKeyValueObservation?
    var onAudioAvailability: ((Bool) -> Void)?
    private var timeObserver: Any?
    /// 슬라이더를 잡고 있는 동안은 진행 보고를 멈춘다(손가락과 싸우지 않게).
    private var isScrubbing = false
    /// 앞부분 캐시를 거칠지. 켜면 미리 받아 둔 앞부분으로 즉시 시작한다.
    private let useStreamingCache: Bool
    /// 캐시 경로에서 반복 재생을 직접 처리하기 위한 관찰자.
    private var loopObserver: NSObjectProtocol?
    /// 영상 비율을 보고 채움/맞춤을 스스로 정할지.
    private let adaptiveGravity: Bool
    /// 영상 크기를 알게 되는 순간을 잡는 관찰자. 크기는 파일을 열어 봐야 알 수 있어서
    /// 만들 때가 아니라 재생 준비가 끝난 뒤에야 정해진다.
    private var sizeObservation: NSKeyValueObservation?

    init(
        videoURL: URL?,
        isPlaying: Bool,
        isPaused: Bool = false,
        isMuted: Bool,
        videoGravity: AVLayerVideoGravity,
        useStreamingCache: Bool = false,
        adaptiveGravity: Bool = false
    ) {
        self.useStreamingCache = useStreamingCache
        self.adaptiveGravity = adaptiveGravity
        super.init(frame: .zero)

        backgroundColor = .black
        playerLayer.videoGravity = videoGravity
        playerLayer.player = player
        layer.addSublayer(playerLayer)
        // 끝나도 큐에서 빼지 않는다. 빼 버리면 currentItem 이 사라져서 되감을 대상이
        // 없어지고, 마지막 프레임에서 멈춘 채로 남는다(반복 재생이 안 되던 이유다).
        player.actionAtItemEnd = .none

        configure(videoURL: videoURL, isPlaying: isPlaying, isPaused: isPaused, isMuted: isMuted)
        startGravityAdaptation()
        displayObservation = playerLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] _, _ in
            self?.reportDisplayReadiness()
        }
        failureObservation = player.observe(\.currentItem?.status, options: [.initial, .new]) { [weak self] _, _ in
            self?.reportPlaybackFailure()
        }
    }

    private func reportDisplayReadiness() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.onReadyForDisplay?(self.playerLayer.isReadyForDisplay)
        }
    }

    private func reportPlaybackFailure() {
        Task { @MainActor [weak self] in
            guard let self, self.player.currentItem?.status == .failed else { return }
            self.onPlaybackFailure?()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// 영상 크기가 잡히는 대로 화면에 알리고, 필요하면 채움/맞춤도 정한다.
    ///
    /// **크기 관찰은 항상 건다.** 서버가 미디어 크기를 모르는 경우가 있어서(쇼츠 목록의
    /// width/height 가 비어 온다) 실제 재생 크기를 아는 곳은 여기뿐이다. 화면은 이 값으로
    /// 영상이 실제 차지하는 높이를 알아 오버레이를 영상 밑변에 맞춘다.
    ///
    /// `adaptiveGravity` 를 켠 곳에서만 채움/맞춤을 함께 정한다. 세로가 가로의 1.6배
    /// 이상이면 쇼츠가 기대하는 세로 영상이라 화면을 꽉 채우고, 정사각·가로는 꽉 채우면
    /// 얼굴까지 잘려 나가므로 통째로 보여 준다.
    private func startGravityAdaptation() {
        sizeObservation = player.observe(
            \.currentItem?.presentationSize, options: [.initial, .new]
        ) { [weak self] player, _ in
            let size = player.currentItem?.presentationSize ?? .zero
            guard size.width > 0, size.height > 0 else { return }
            let isTall = size.height / size.width >= 1.6
            let item = player.currentItem
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.adaptiveGravity {
                    self.playerLayer.videoGravity = isTall ? .resizeAspectFill : .resizeAspect
                }
                // 크기를 알 만큼 로드됐으면 트랙 구성도 정해졌다. 소리가 없는 영상이면
                // 음소거 버튼이 할 일이 없으므로 화면에 그렇게 알린다.
                if let item, let asset = item.asset as AVAsset? {
                    let hasAudio = try? await asset.loadTracks(withMediaType: .audio).isEmpty == false
                    self.onAudioAvailability?(hasAudio ?? true)
                }
            }
        }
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
    func configure(videoURL: URL?, isPlaying: Bool, isPaused: Bool = false, isMuted: Bool) {
        // 받아 둔 파일이 있으면 로컬로 튼다. 없으면 원격 그대로 틀되, **지금 재생 중이 아닐 때만**
        // 뒤로 받아 둔다.
        //
        // 재생하면서 같은 파일을 동시에 내려받으면 좁은 회선을 둘이 나눠 쓰게 돼서 지금 보고
        // 있는 영상이 오히려 끊긴다. 탐색 카드는 옆 카드가 멈춘 채로 미리 만들어지므로,
        // 그때 받아 두면 넘겼을 때는 이미 로컬에 있다.
        // 캐시를 거칠 때는 여기서 또 받지 않는다.
        //
        // 중계기가 이미 Range 로 받아 파일에 쌓고 있는데 CallMediaCache 가 같은 파일을
        // 통째로 또 받으면(200) 회선이 반으로 갈린다. 실제로 12MB 짜리가 두 번씩
        // 흘러 90초가 걸렸다. 중계기가 켜진 화면은 그쪽에만 맡긴다.
        // 쇼츠 전용 전체 다운로드 캐시는 이미 file URL을 넘긴다. 그 파일을 일반 캐시가
        // 다시 내려받으려 하지 않도록 그대로 재생한다.
        let resolved = (useStreamingCache || videoURL?.isFileURL == true)
            ? videoURL
            : videoURL.map { CallMediaCache.shared.playbackURL(for: $0) }
        if !useStreamingCache,
           !isPlaying,
           let videoURL,
           !videoURL.isFileURL,
           resolved == videoURL {
            CallMediaCache.shared.prefetch([videoURL])
        }

        shouldPlay = isPlaying && !isPaused
        // **바뀐 영상일 때만** 새로 만든다. 기준은 넘겨받은 원본 주소이지 해석된 주소가 아니다.
        //
        // 해석된 주소로 비교하면, 재생 도중에 캐시 다운로드가 끝나 원격 주소가 로컬 파일
        // 주소로 바뀌는 순간 같은 영상인데도 플레이어를 새로 만들어 처음부터 다시 튼다.
        // 탭으로 멈췄다 풀 때 configure 가 한 번 더 도는데, 하필 그때 바뀌어 있으면
        // 되감긴 것처럼 보인다. 이번 재생은 열어 둔 주소로 끝까지 가고, 받아 둔 파일은
        // 다음번에 쓴다.
        if sourceURL != videoURL {
            sourceURL = videoURL
            currentURL = resolved
            // AVPlayerLooper 는 내부적으로 다음 아이템을 메인 큐에 비동기로 넣는다.
            // 참조만 nil 로 만든 뒤 곧바로 큐를 비우고 새 루퍼를 만들면, 이전 루퍼의
            // 예약 작업이 뒤늦게 같은 큐에 아이템을 넣으면서 AVFoundation 예외로 앱이
            // 종료된다. 반복을 먼저 명시적으로 끊은 뒤 큐를 교체한다.
            player.pause()
            playerLooper?.disableLooping()
            playerLooper = nil
            if let loopObserver {
                NotificationCenter.default.removeObserver(loopObserver)
                self.loopObserver = nil
            }
            player.removeAllItems()
            // 새 영상은 언제나 처음부터 시작한다.
            wasPlaying = false

            if let resolved {
                if useStreamingCache && !resolved.isFileURL {
                    // 캐시를 거칠 때는 **AVPlayerLooper 를 쓰지 않는다.**
                    //
                    // Looper 는 템플릿 아이템을 복사해 큐에 계속 채워 넣는데, 그 복사본이
                    // 우리가 붙인 resourceLoader 델리게이트를 물고 가지 못한다. 그러면
                    // 재생기가 `dokistream://` 을 열 줄 몰라 `unsupported URL` 로 죽고
                    // 화면이 검은 채로 남는다.
                    //
                    // 대신 끝까지 가면 처음으로 되감아 다시 트는 방식으로 반복한다.
                    let item = StreamingCache.shared.playerItem(for: resolved)
                    player.insert(item, after: nil)
                    loopObserver = NotificationCenter.default.addObserver(
                        forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main
                    ) { [weak self] _ in
                        guard let self else { return }
                        self.player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero) { _ in
                            if self.shouldPlay { self.player.play() }
                        }
                    }
                } else {
                    let item = AVPlayerItem(url: resolved)
                    playerLooper = AVPlayerLooper(player: player, templateItem: item)
                }
                startProgressUpdates()
            } else {
                stopProgressUpdates()
            }
        }

        player.isMuted = isMuted

        // 되감는 건 **화면에 새로 들어왔을 때뿐**이다. 손으로 멈췄다 푼 건 여기 안 걸린다
        // (isPaused 는 wasPlaying 을 건드리지 않는다) — 그래야 멈춘 자리에서 이어진다.
        if isPlaying, !wasPlaying {
            player.seek(to: .zero)
            pausedAt = nil
        }
        wasPlaying = isPlaying

        // 멈추는 순간의 위치를 적어 둔다.
        if isPaused, !wasPaused {
            pausedAt = player.currentTime()
        }
        // 다시 트는데 재생 위치가 처음으로 돌아가 있으면 적어 둔 자리로 되돌린다.
        //
        // 위의 seek 조건만으로는 부족했다. 무엇이 되었든(뷰가 다시 만들어지거나, 루퍼가
        // 아이템을 갈아 끼우거나) 위치가 0 으로 돌아가는 길이 있으면 사용자에게는 그냥
        // '처음부터 다시 시작'으로 보인다. 그래서 원인을 따지지 않고 위치로 판단한다.
        if wasPaused, !isPaused, let mark = pausedAt {
            let now = player.currentTime()
            if CMTimeGetSeconds(mark) > 0.3,
               CMTimeGetSeconds(now) < CMTimeGetSeconds(mark) - 0.3 {
                player.seek(to: mark, toleranceBefore: .zero, toleranceAfter: .zero)
            }
            pausedAt = nil
        }
        wasPaused = isPaused

        setPlaying(shouldPlay)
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
        // 스스로 정하기로 한 경우 밖에서 준 값은 무시한다. SwiftUI 는 갱신 때마다 이걸
        // 부르는데, 그때 기본값으로 되돌리면 맞춰 놓은 비율이 곧바로 풀린다.
        guard !adaptiveGravity else { return }
        playerLayer.videoGravity = gravity
    }

    // MARK: - 플레이바

    /// 0.1초마다 현재 시각을 알린다. 슬라이더를 잡고 있는 동안은 보내지 않는다 —
    /// 손가락이 옮긴 위치를 재생기가 도로 덮어써서 손잡이가 튀기 때문이다.
    private func startProgressUpdates() {
        stopProgressUpdates()
        let interval = CMTime(seconds: 0.1, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) {
            [weak self] time in
            guard let self, !self.isScrubbing else { return }
            let duration = self.player.currentItem?.duration.seconds ?? 0
            guard duration.isFinite, duration > 0 else { return }
            self.onProgress?(time.seconds, duration)
        }
    }

    private func stopProgressUpdates() {
        if let timeObserver {
            player.removeTimeObserver(timeObserver)
            self.timeObserver = nil
        }
    }

    /// 슬라이더를 놓았을 때. **정확히 그 지점으로** 간다.
    ///
    /// 허용치를 기본값으로 두면 가장 가까운 키프레임으로 스냅되는데, 우리 파일은
    /// 키프레임이 맨 앞 하나뿐이라(x264 기본 간격이 250프레임) 어디를 눌러도 처음으로
    /// 돌아간다. 15초짜리는 앞 키프레임부터 다시 디코딩해도 금방이라 정확도를 택한다.
    func seek(to seconds: TimeInterval) {
        let time = CMTime(seconds: seconds, preferredTimescale: 600)
        player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
        pausedAt = time
    }

    /// 슬라이더를 잡는 순간. 진행 보고를 멈추고 재생도 세운다.
    func beginScrub() {
        isScrubbing = true
        player.pause()
    }

    /// 놓은 뒤. 원래 재생 중이었으면 이어서 튼다.
    func resumeAfterScrub() {
        isScrubbing = false
        if shouldPlay { player.play() }
    }

    deinit {
        player.pause()
        playerLooper?.disableLooping()
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        if let loopObserver { NotificationCenter.default.removeObserver(loopObserver) }
        sizeObservation?.invalidate()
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
    /// 번들 폴백 영상 이름. nil 이면 폴백 없이 서버 클립만 쓴다.
    let placeholderResourceName: String?
    var fileExtension: String = "mp4"
    /// 서버에서 받은 무드별 대기(idle) 영상 풀. 비어 있으면 번들 placeholder 로 폴백한다.
    var idleURLs: [URL] = []
    /// 지금 그리는 단계. 이 값이 바뀌면 **돌던 영상을 끊고** 즉시 갈아 끼운다 —
    /// 옷을 갈아입었는데 한 바퀴(최대 10초)를 기다리면 고장으로 읽힌다.
    var stage: Int?
    /// 이번 턴에 순서대로 재생할 클립(reaction -> speaking -> followup).
    @Binding var queuedResponses: [CallSessionQueueItem]
    var isMuted: Bool = false
    var videoGravity: AVLayerVideoGravity = .resizeAspectFill
    /// 영상이 아직 첫 프레임을 못 낸 순간에 대신 깔아 둘 이미지(**지금 단계의 사진**).
    /// 프로필 사진을 넣으면 다른 단계 의상이 번쩍이므로 넣지 않는다. 없으면 검은 화면.
    var posterURL: URL?
    var onResponsePlaybackStarted: ((UUID) -> Void)?
    /// 응답 시퀀스(reaction -> speaking -> followup) 재생 중인지 알린다.
    var onResponsePlayingChanged: ((Bool) -> Void)?
    /// 서버가 정한 캐릭터별 배속(call.video_rate). nil 이면 기본 규칙(대기 원속도·연출 1.4).
    var rateOverride: Float? = nil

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
        // 대기 영상을 틀기 전에 넣어야 첫 바퀴부터 그 속도로 돈다.
        view.setRateOverride(rateOverride)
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

        // 단계가 바뀌었으면 지금 나오는 것까지 끊고 즉시 갈아 끼운다.
        //
        // 단, 갈아입기는 단계 변경(liveStage)이 먼저 오고 새 단계의 대기 목록은
        // 다운로드가 끝난 뒤 별도 업데이트로 온다. 단계가 바뀐 그 패스에서만
        // immediate 를 켜면 이전 목록에 헛발질하고, 정작 새 목록이 온 패스에서는
        // 꺼져 있어 한 바퀴를 기다리게 된다. 그래서 신호를 들고 있다가
        // 목록이 실제로 바뀌는 순간 발동한다.
        if context.coordinator.lastStage != nil, context.coordinator.lastStage != stage {
            context.coordinator.awaitingStageIdleSwap = true
        }
        context.coordinator.lastStage = stage
        let urlsChanged = idleURLs != context.coordinator.lastIdleURLs
        context.coordinator.lastIdleURLs = idleURLs
        let switched = context.coordinator.awaitingStageIdleSwap && urlsChanged
        if switched { context.coordinator.awaitingStageIdleSwap = false }
        uiView.setIdleURLs(idleURLs, immediate: switched)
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
        uiView.setRateOverride(rateOverride)
        uiView.ensurePlaying()
    }

    final class Coordinator {
        var onResponsePlaybackStarted: ((UUID) -> Void)?
        var onResponsePlayingChanged: ((Bool) -> Void)?
        /// 직전에 그리던 단계. 이 값이 바뀌면 옷을 갈아입은 것이라 즉시 교체한다.
        var lastStage: Int?
        /// 갈아입기 뒤 새 단계의 대기 목록을 기다리는 중. 목록이 실제로 바뀌는
        /// 업데이트에서 즉시 교체를 발동하고 끈다.
        var awaitingStageIdleSwap = false
        /// 직전에 뷰로 넘긴 대기 목록. 목록이 바뀐 패스를 알아보는 용도.
        var lastIdleURLs: [URL] = []
    }
}

final class CallSessionPlayerContainerView: UIView {
    private enum Mode {
        case placeholder
        case response
    }

    /// 전환 대상을 기다려 주는 한도.
    ///
    /// 기다리는 동안 나가는 영상은 계속 돌고 있으므로 화면이 비지 않는다. 그래서 어설프게
    /// 넘어가는 것보다 기다리는 편이 언제나 낫다 — 다만 영영 붙잡혀 있으면 안 되니 한도를 둔다.
    private enum TransitionWait {
        /// 파일을 끝까지 받는 데 주는 시간. 넘기면 스트리밍으로 폴백한다.
        ///
        /// 넉넉히 준다. 8초로 뒀더니 7MB 짜리(이 회선에서 6~9초)가 아슬아슬하게 걸려
        /// 스트리밍으로 떨어졌고, 그러면 재생 도중 버퍼가 말라 화면이 멈췄다.
        /// 기다리는 동안 앞 클립이 계속 돌기 때문에 기다림 자체는 화면에 드러나지 않는다.
        static let download: TimeInterval = 30
        /// 받아 둔 걸로 재생 준비가 되기까지 주는 시간.
        static let ready: TimeInterval = 5
    }

    /// 재생이 이만큼 앞으로 못 나가면 멈춘 것으로 보고 손을 쓴다.
    private static let stallWatchdog: TimeInterval = 3

    /// 통화 영상 재생 속도.
    ///
    /// 대기(idle)와 발화(speaking)는 **원속도**다. 대기는 계속 도는 배경이라 빨리 감으면
    /// 안절부절 못하는 사람처럼 보이고, 발화는 입 모양이 소리와 어긋나기 때문이다.
    /// 나머지(반응·감정·행동)는 한 번 보고 지나가는 연출이라 늘어지지 않게 빠르게 튼다.
    private enum PlaybackRate {
        static let normal: Float = 1.0
        static let quick: Float = 1.4
    }

    /// 서버가 정한 캐릭터별 배속(call.video_rate). 있으면 대기·반응·감정을 모두 이 속도로 튼다.
    private var rateOverride: Float?

    /// 지금 틀어야 할 속도. 무엇을 재생 중인지에 따라 갈린다.
    /// 발화 클립은 서버 배속이 있어도 원속도다 — 입 모양이 소리와 어긋난다.
    private var currentRate: Float {
        if mode == .response, isSpeakingClip { return PlaybackRate.normal }
        if let rateOverride { return rateOverride }
        return mode == .response ? PlaybackRate.quick : PlaybackRate.normal
    }

    func setRateOverride(_ rate: Float?) {
        guard rate != rateOverride else { return }
        rateOverride = rate
        // 이미 돌고 있으면 바로 바꾼다. 멈춰 있거나 갈아 끼우는 중이면 다음 재생이 이 값을 쓴다.
        if activePlayer.rate != 0, !isTransitioning {
            activePlayer.rate = currentRate
        }
    }

    /// 지금 도는 응답이 발화 클립인가. `speechDuration` 이 있는 항목이 발화다.
    private var isSpeakingClip = false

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
    /// 들어올 아이템이 '끊김 없이 이어 틀 만큼' 버퍼를 채웠는지 지켜본다.
    private var overlayBufferObserver: NSKeyValueObservation?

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
    private var stallObserver: NSObjectProtocol?
    private var stallRecoveryObserver: NSKeyValueObservation?
    private var watchdogTimer: DispatchSourceTimer?
    /// 직전 확인 때의 재생 시각. 그대로면 굳은 것으로 본다.
    private var lastObservedTime: CMTime?
    private var isTransitioning = false
    private var hasStartedPlayback = false
    /// 첫 영상이 뜬 뒤로는 포스터를 다시 보여 주지 않는다.
    private var posterRetired = false
    var onResponsePlaybackStarted: ((UUID) -> Void)?
    var onResponsePlayingChanged: ((Bool) -> Void)?

    init(
        placeholderResourceName: String?,
        fileExtension: String,
        videoGravity: AVLayerVideoGravity
    ) {
        placeholderURL = placeholderResourceName.flatMap { name in
            Bundle.main.url(forResource: name, withExtension: fileExtension)
                ?? Bundle.main.url(forResource: name, withExtension: fileExtension, subdirectory: "Resources")
        }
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

        // 재생 도중 버퍼가 말라 멈춘 경우. 알림만 오고 아무도 되살리지 않으면 화면이
        // 그대로 굳는다 — 클립이 중간에 멈춰 버리던 게 이것이다.
        stallObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.playbackStalledNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self, let item = notification.object as? AVPlayerItem else { return }
            guard item === self.activeQueuePlayer.currentItem else { return }
            self.recoverFromStall(item)
        }

        startPlaybackWatchdog()
    }

    /// 버퍼가 다시 찰 때까지 기다렸다가 이어서 튼다.
    private func recoverFromStall(_ item: AVPlayerItem) {
        stallRecoveryObserver?.invalidate()
        stallRecoveryObserver = item.observe(
            \.isPlaybackLikelyToKeepUp, options: [.initial, .new]
        ) { [weak self] observed, _ in
            guard let self, observed.isPlaybackLikelyToKeepUp else { return }
            DispatchQueue.main.async {
                self.stallRecoveryObserver?.invalidate()
                self.stallRecoveryObserver = nil
                guard item === self.activeQueuePlayer.currentItem, !self.isTransitioning else { return }
                self.activeQueuePlayer.rate = self.currentRate
            }
        }
    }

    /// 재생 시각이 앞으로 나아가는지 주기적으로 확인한다.
    ///
    /// 멈춤 알림조차 안 오는 경우가 있다(아이템이 죽었거나 전환이 도중에 끊긴 경우).
    /// 그러면 통화가 영영 그 화면에 머문다. 마지막 안전장치로 직접 확인해서 되살린다.
    private func startPlaybackWatchdog() {
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + Self.stallWatchdog, repeating: Self.stallWatchdog)
        timer.setEventHandler { [weak self] in
            guard let self, self.window != nil, !self.isTransitioning else { return }
            let player = self.activeQueuePlayer
            guard let item = player.currentItem else { return }

            // backdrop 을 지금 화면으로 갱신해 둔다.
            //
            // 대기 큐는 다음 편으로 스스로 넘어가기 때문에 그 순간을 미리 알 수 없다.
            // 주기적으로 찍어 두는 것이 그 틈을 덮는 유일한 방법이다. 첫 영상이 뜨기
            // 전에는 프로필 포스터가 제 역할을 하므로 건드리지 않는다.
            if self.posterRetired, player.rate != 0 {
                self.captureFreezeFrame()
            }

            let now = item.currentTime()
            defer { self.lastObservedTime = now }

            // 멈춰 있어야 하는 상태(발화 대기 등)가 아닌데 시각이 그대로면 굳은 것이다.
            guard player.rate != 0, let last = self.lastObservedTime else { return }
            guard CMTimeCompare(now, last) == 0 else { return }

            if item.isPlaybackLikelyToKeepUp {
                // 버퍼는 찼는데 안 나간다 — 밀어 준다.
                player.rate = currentRate
            } else {
                self.recoverFromStall(item)
            }
        }
        timer.resume()
        watchdogTimer = timer
    }

    /// 아이템이 끝났거나 실패했을 때의 공통 처리.
    private func handleItemFinished(_ item: AVPlayerItem?) {
        guard let item else { return }

        // 교차가 도는 중에는 아무것도 하지 않는다.
        //
        // 나가는 영상을 미리 멈추지 않게 바꾸면서(화면이 얼어붙던 문제) 전환 도중에 그
        // 영상이 끝까지 가 종료 알림을 낼 수 있게 됐다. 그대로 두면 여기서 다음 전환을
        // 요청하는데, switchClip 은 isTransitioning 가드에 걸려 실제 전환 없이 onCommitted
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
            // 기다리고 있던 응답이 있으면 대기를 더 돌리지 않고 바로 넘어간다.
            if !responseQueue.isEmpty {
                playResponse(responseQueue.removeFirst())
                return
            }
            topUpIdleQueue()
            // 아이템이 실패로 제거됐으면 큐가 비어 재생이 멈출 수 있어 다시 세운다.
            if activeQueuePlayer.currentItem == nil {
                startIdleLoop()
            } else {
                activeQueuePlayer.rate = currentRate
            }
            return
        }

        guard mode == .response, item === currentResponseItem else { return }

        // 발화 시간을 채우는 중이면 같은 클립을 처음부터 다시 정재생한다.
        // 넘어가는 시점은 마감 타이머가 정한다.
        if speechEndTimer != nil {
            activeQueuePlayer.seek(to: .zero) { [weak self] _ in
                guard let self, self.mode == .response else { return }
                self.activeQueuePlayer.rate = self.currentRate
            }
            return
        }

        // 큐가 남아 있으면 대기로 돌아가지 않고 다음 클립으로 바로 잇는다
        // (reaction -> speaking -> followup 이 끊기지 않게).
        if let next = responseQueue.first {
            // 다음 클립이 아직 다 안 받혔으면 이 클립을 한 번 더 튼다.
            //
            // 응답 클립은 마지막 프레임에서 멈추게 해 뒀다(actionAtItemEnd = .pause).
            // 교차하는 동안 화면이 비지 않게 하려던 것인데, 다음 클립을 기다리는 동안에도
            // 그대로 얼어붙는다 — 말하기 전 영상이 나오다 멈추던 게 이것이다.
            // 정지 화면으로 몇 초를 때우느니 같은 동작을 한 번 더 보여 주는 게 낫다.
            guard isFullyDownloaded(next.url) else {
                CallMediaCache.shared.prefetchOrdered(responseQueue.map(\.url))
                replayCurrentResponse()
                return
            }
            playResponse(responseQueue.removeFirst())
        } else {
            startPlaceholder(animated: true)
        }
    }

    /// 지금 응답 클립을 처음부터 다시 튼다. 다음 것이 준비될 때까지 버티는 용도라
    /// 다 돌면 `handleItemFinished` 가 다시 와서 그때 준비됐는지 확인한다.
    private func replayCurrentResponse() {
        activeQueuePlayer.seek(to: .zero) { [weak self] _ in
            guard let self, self.mode == .response else { return }
            self.activeQueuePlayer.rate = self.currentRate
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
        if let stallObserver {
            NotificationCenter.default.removeObserver(stallObserver)
        }
        watchdogTimer?.cancel()
        stallRecoveryObserver?.invalidate()
        overlayStatusObserver?.invalidate()
        overlayBufferObserver?.invalidate()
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
    /// 달라서, 잠깐 비쳐도 "다른 단계 영상이 끼어들었다"로 보인다.
    ///
    /// 그렇다고 backdrop 을 걷어 버리면 그 자리에 뷰의 검은 배경이 드러난다
    /// (`AVPlayerLayer` 는 아이템이 없으면 투명하다). 프로필 사진 대신 **직전 영상 프레임**을
    /// 깔아 둔다. 방금까지 보던 그 화면이라 레이어가 비어도 영상이 이어지는 것처럼 보인다.
    private func retirePoster() {
        guard !posterRetired else { return }
        posterRetired = true
        captureFreezeFrame()
    }

    /// 지금 화면에 떠 있는 영상 프레임을 찍어 backdrop 으로 깐다.
    ///
    /// 레이어가 비는 순간(아이템 교체·큐 자동 전환·재시작)은 길어야 몇 프레임이지만,
    /// 그동안 뒤가 검으면 눈에 확 띈다. 정지 프레임으로 덮으면 그 틈이 보이지 않는다.
    /// backdrop 을 늘 "방금 나온 프레임"으로 유지한다.
    ///
    /// idle 클립이 다음 편으로 넘어가는 순간 플레이어 레이어가 한 프레임 비는데,
    /// 그때 뒤에 깔린 그림이 그대로 비친다. 예전에는 그게 프로필 포스터라
    /// 전혀 다른 사진이 번쩍였다. 0.5초마다 현재 프레임을 찍어 두면 이음새에
    /// 비치는 것도 방금 그 장면이라 눈에 안 띈다.
    private var freezeTimer: Timer?

    override func removeFromSuperview() {
        freezeTimer?.invalidate()
        freezeTimer = nil
        super.removeFromSuperview()
    }

    private func startFreezeRefresher() {
        guard freezeTimer == nil else { return }
        freezeTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.captureFreezeFrame()
        }
    }

    private func captureFreezeFrame() {
        guard window != nil, videoStack.bounds.width > 1, videoStack.bounds.height > 1 else { return }
        // 실제로 영상이 떠 있을 때만 찍는다. 비어 있을 때 찍으면 검은 사각형을
        // backdrop 에 그대로 박아 넣는 셈이라 고치려던 것을 오히려 굳혀 버린다.
        guard activeQueuePlayer.currentItem != nil else { return }

        let renderer = UIGraphicsImageRenderer(bounds: videoStack.bounds)
        let frame = renderer.image { _ in
            videoStack.drawHierarchy(in: videoStack.bounds, afterScreenUpdates: false)
        }
        posterView.image = frame
        posterView.isHidden = false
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

    /// 대기 영상 목록을 갈아 끼운다.
    ///
    /// `immediate` 가 켜지면 **지금 나오는 것까지 끊고** 새 목록으로 다시 시작한다.
    /// 옷을 갈아입을 때가 그 경우다 — 사용자가 방금 고른 것이 한 바퀴(최대 10초)를
    /// 기다려야 나오면 고장으로 읽힌다. 무드가 바뀌는 정도라면 이음매가 없는 쪽이
    /// 나으므로 끄고 부른다.
    func setIdleURLs(_ urls: [URL], immediate: Bool = false) {
        guard urls != idleURLs else { return }
        let hadNone = idleURLs.isEmpty
        idleURLs = urls
        idleIndex = 0

        // **미리 물려 둔 옛 목록의 아이템을 걷어낸다.**
        //
        // 목록만 갈아 끼우면 큐와 반대 슬롯에 이미 들어간 이전 단계 클립이 그대로
        // 남는다. 3단계 통화 중에 1단계 영상이 튀어나오던 게 이것이다.
        // 지금 화면에 나오는 것(currentItem)은 건드리지 않는다 — 그건 끊긴다.
        if !hadNone {
            let keep = Set(urls.map { CallMediaCache.shared.playbackURL(for: $0) })
            for slot in [PlayerSlot.primary, .overlay] {
                let p = player(for: slot)
                for item in p.items() where item !== p.currentItem {
                    guard let asset = item.asset as? AVURLAsset, !keep.contains(asset.url) else { continue }
                    p.remove(item)
                    idleItems.remove(ObjectIdentifier(item))
                }
            }
            if let prepared = preparedIdle, !urls.contains(prepared.url) {
                player(for: prepared.slot).removeAllItems()
                preparedIdle = nil
            }
            topUpIdleQueue()
        }

        // 갈아입기는 지금 나오는 것부터 바꾼다. `startIdleLoop` 이 두 큐를 비우고
        // 새 목록으로 다시 시작하며, 정지 프레임을 찍어 두어 검은 틈이 없다.
        if (hadNone || immediate), !urls.isEmpty, mode == .placeholder, !isTransitioning {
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

    private func startPlaceholderLooper() {
        startIdleLoop()
    }

    /// 대기 재생을 primary 슬롯에서 새로 시작한다(앱 진입·풀 교체 시).
    private func startIdleLoop() {
        isSpeakingClip = false
        // 아래에서 두 큐를 다 비운다. 새 아이템이 첫 프레임을 낼 때까지 레이어가 비므로
        // 지금 화면을 찍어 두지 않으면 그 틈이 검게 뜬다(교차 없이 갈아끼우는 경로다).
        captureFreezeFrame()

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
        primaryPlayer.rate = currentRate
        startFreezeRefresher()
    }

    /// 재생 중인 편 뒤로 다음 1편을 항상 미리 넣어 둔다. AVQueuePlayer 가 미리 버퍼링하므로
    /// 클립이 넘어갈 때 네트워크를 기다리지 않는다(= 검은 화면이 안 뜬다).
    private func topUpIdleQueue() {
        let player = activeQueuePlayer
        // 풀을 한 바퀴 넘게 뒤지지 않는다(다 안 받힌 상태면 계속 건너뛰게 되므로).
        var attempts = 0
        let limit = max(idleURLs.count, 1) + 1

        while player.items().count < 2, attempts < limit, let next = nextIdleURL() {
            attempts += 1

            if !isFullyDownloaded(next) {
                CallMediaCache.shared.prefetch([next])
                // 지금 틀 게 아무것도 없으면 덜 받았어도 넣는다 — 검은 화면보다는 낫다.
                // 뒤에 미리 넣어 두는 '다음 편'은 다 받은 것만 쓴다. 안 그러면 자동으로
                // 넘어가는 순간 버퍼링에 걸려 끊긴다.
                guard player.items().isEmpty else { continue }
            }

            // 받아 둔 게 있으면 반드시 그 파일로 튼다.
            //
            // 원격 URL 로 아이템을 만들면 캐시에 파일이 멀쩡히 있어도 네트워크로 다시
            // 받는다 — 대기 영상이 한 바퀴 돌 때마다 새로 스트리밍하니 회선 상태에 따라
            // 뚝뚝 끊겼다. 응답 클립은 이미 `playbackURL` 을 거쳐 오는데 대기 영상만 빠져 있었다.
            let item = AVPlayerItem(url: CallMediaCache.shared.playbackURL(for: next))
            item.preferredForwardBufferDuration = 0
            guard player.canInsert(item, after: nil) else { break }
            player.insert(item, after: nil)
            idleItems.insert(ObjectIdentifier(item))
        }
    }

    private func isFullyDownloaded(_ url: URL) -> Bool {
        url.isFileURL || CallMediaCache.shared.isCached(url)
    }

    /// 응답 영상이 도는 동안 다음 대기 영상을 미리 만들어 반대 슬롯에 물려 둔다.
    ///
    /// 이게 없으면 응답이 끝난 *뒤에야* 대기 아이템을 만들기 시작한다. 그 사이 두 플레이어
    /// 모두 아무것도 안 물고 있어서 뒤에 깔린 포스터 사진이 그대로 비친다 — 통화 중에
    /// 갑자기 다른 옷차림의 정지 사진이 1초쯤 뜨던 게 이것이다.
    private func prepareNextIdle() {
        guard let url = nextIdleURL() else { return }
        // 아직 다 안 받은 건 미리 물리지 않는다. 받아만 두고, 전환 시점에 switchClip 이
        // 다 받아지기를 기다렸다가 그때 아이템을 만든다.
        guard isFullyDownloaded(url) else {
            CallMediaCache.shared.prefetch([url])
            return
        }
        let slot = incomingSlot()
        let player = player(for: slot)
        // 위에서 받아 둔 걸 확인했으니 그 파일로 문다(원격 URL 이면 다시 받는다).
        let item = AVPlayerItem(url: CallMediaCache.shared.playbackURL(for: url))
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
            switchClip(to: idleURL, prepared: prepared?.item, onIncomingPlaying: nil) { [weak self] in
                guard let self else { return }
                self.mode = .placeholder
                self.isSpeakingClip = false
                self.currentResponseItem = nil
                if let item = self.activeQueuePlayer.currentItem {
                    self.idleItems.insert(ObjectIdentifier(item))
                }
                self.topUpIdleQueue()
                // 이 교차가 도는 동안 응답이 도착했을 수 있다. 그때 enqueueResponse 는
                // isTransitioning 에 막혀 큐에만 넣어 뒀으므로, 여기서 곧바로 넘긴다.
                // 이게 없으면 응답이 대기열에 갇힌 채 대기 영상만 계속 돈다.
                if !self.responseQueue.isEmpty {
                    self.playResponse(self.responseQueue.removeFirst())
                }
            }
        } else {
            startIdleLoop()
        }
    }

    private func playResponse(_ item: QueuedResponse) {
        switchClip(to: item.url, onIncomingPlaying: { [weak self] in
            self?.onResponsePlaybackStarted?(item.id)
        }) { [weak self] in
            guard let self else { return }
            self.isSpeakingClip = (item.speechDuration ?? 0) > 0.4
            self.mode = .response
            self.currentResponseItem = self.activeQueuePlayer.currentItem
            // 종류가 정해진 뒤라야 맞는 속도가 나온다 — 위 switchClip 은 아직 옛 값으로 걸었다.
            self.activeQueuePlayer.rate = self.currentRate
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

    /// 발화 길이 동안 정재생만 한다. 클립이 먼저 끝나면 처음부터 다시 틀어 시간을 채운다.
    /// (역재생은 쓰지 않는다)
    ///
    /// 발화가 끝나도 **그 자리에서 끊지 않는다.** 돌고 있는 클립은 끝까지 재생하고 그다음에
    /// 넘어간다 — 중간에 잘라 내면 동작이 뚝 끊겨 보인다. 끊고 들어가도 되는 건 대기 영상뿐이다.
    ///
    /// 방법은 타이머만 내려놓는 것이다. `handleItemFinished` 는 `speechEndTimer` 가 살아
    /// 있을 때만 되감아 다시 틀므로, 타이머가 없어지면 이번 재생이 끝나는 순간 다음으로 넘어간다.
    private func startSpeechHold(duration: TimeInterval) {
        cancelSpeechTimers()

        let end = DispatchSource.makeTimerSource(queue: .main)
        end.schedule(deadline: .now() + duration)
        end.setEventHandler { [weak self] in
            guard let self, self.mode == .response else { return }
            self.cancelSpeechTimers()

            // 이미 끝나서 마지막 프레임에 멈춰 있으면(actionAtItemEnd = .pause) 종료 알림이
            // 다시 오지 않는다. 그대로 두면 통화가 멈추므로 여기서 직접 넘긴다.
            let item = self.currentResponseItem
            let atEnd = item.map { $0.currentTime() >= $0.duration && $0.duration.isNumeric } ?? true
            guard self.activeQueuePlayer.rate == 0 || atEnd else { return }
            self.drainResponseQueueOrIdle()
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

    private func switchClip(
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

        let beginSwitch = { [weak self] in
            guard let self else { return }
            self.clearIncomingObservers()

            incoming.seek(to: .zero) { _ in
                // 대기 큐는 다음 편으로 스스로 넘어가야 하므로 이 슬롯은 .advance 로 되돌린다
                // (응답을 틀 때 .pause 로 바꿔 뒀다).
                incoming.actionAtItemEnd = .advance
                incoming.rate = self.currentRate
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
                    // 들어온 영상으로 backdrop 을 갱신한다. 다음에 레이어가 비는 순간
                    // (대기 큐가 스스로 다음 편으로 넘어갈 때 등)을 이 프레임이 덮는다.
                    self.captureFreezeFrame()
                }

                // 페이드 없이 그 자리에서 바꾼다.
                //
                // 들어올 영상은 위에서 '이어 틀 수 있을 만큼' 버퍼가 찰 때까지 기다렸고
                // 이미 재생을 시작한 상태다. 그래서 지금 바꾸면 곧바로 다음 프레임이 이어진다 —
                // 클립이 바뀌었다기보다 한 편이 계속 도는 것처럼 보인다.
                //
                // 예전에는 1.15초 알파 교차를 걸었는데, 두 영상이 겹쳐 비치는 그 구간이
                // 오히려 '전환이 일어났다'를 드러냈다.
                self.overlayContainer.alpha = 1
                self.primaryContainer.alpha = 0
                commit()
            }
        }

        // 미리 물려 둔 아이템이 이 슬롯 큐에 그대로 있으면 재사용한다. 다시 만들면
        // 버퍼링을 처음부터 하게 돼서 미리 준비한 의미가 없어진다.
        if let prepared, incoming.items().first === prepared {
            awaitPlayable(prepared, begin: beginSwitch)
            return
        }

        // 파일을 끝까지 받고 나서 아이템을 만든다. 받는 동안 나가는 영상은 계속 돌기 때문에
        // 화면은 멀쩡하고, 넘어간 뒤에 버퍼링으로 끊길 일도 없다.
        CallMediaCache.shared.localURL(for: url, timeout: TransitionWait.download) { [weak self] resolved in
            guard let self, self.isTransitioning else { return }
            let item = AVPlayerItem(url: resolved)
            item.preferredForwardBufferDuration = 0
            incoming.removeAllItems()
            incoming.insert(item, after: nil)
            self.awaitPlayable(item, begin: beginSwitch)
        }
    }

    private func clearIncomingObservers() {
        overlayStatusObserver?.invalidate()
        overlayStatusObserver = nil
        overlayBufferObserver?.invalidate()
        overlayBufferObserver = nil
    }

    /// 이 아이템이 **실제로 이어서 틀 수 있는 상태**가 됐을 때 `begin` 을 부른다.
    ///
    /// `readyToPlay` 만 보고 넘기면 안 된다. 그건 첫 프레임을 낼 수 있다는 뜻일 뿐,
    /// 이어 갈 만큼 받아 뒀다는 뜻이 아니다 — 그 상태로 교차하면 넘어가자마자 버퍼링에
    /// 걸려 끊긴다. `isPlaybackLikelyToKeepUp` 까지 기다린다(다 받은 로컬 파일이면
    /// 사실상 곧바로 참이 되므로 기다림이 없다).
    private func awaitPlayable(_ item: AVPlayerItem, begin: @escaping () -> Void) {
        clearIncomingObservers()

        var fired = false
        let abort = { [weak self] in
            guard let self else { return }
            fired = true
            self.clearIncomingObservers()
            self.isTransitioning = false
            self.drainResponseQueueOrIdle()
        }
        let check = { [weak self] in
            guard let self, !fired, self.isTransitioning else { return }
            guard item.status == .readyToPlay else { return }
            guard item.isPlaybackLikelyToKeepUp || item.isPlaybackBufferFull else { return }
            fired = true
            begin()
        }

        // .initial 을 함께 준다 — 관찰자를 붙이기 직전에 이미 준비가 끝났으면 [.new] 만으로는
        // 콜백이 오지 않아 isTransitioning 이 영영 풀리지 않고 응답 재생이 멈춰 버린다.
        overlayStatusObserver = item.observe(
            \.status, options: [.initial, .new]
        ) { observed, _ in
            // 이 클립은 포기하고 다음 것으로 넘어갈 수 있게 잠금을 푼다.
            DispatchQueue.main.async { observed.status == .failed ? abort() : check() }
        }
        overlayBufferObserver = item.observe(
            \.isPlaybackLikelyToKeepUp, options: [.initial, .new]
        ) { _, _ in
            DispatchQueue.main.async { check() }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + TransitionWait.ready) {
            guard !fired else { return }
            // 버퍼가 덜 찼어도 틀 수는 있는 상태면 넘긴다. 더 기다려 봐야 정지 화면만 길어진다.
            if item.status == .readyToPlay {
                fired = true
                begin()
            } else {
                abort()
            }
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
            activePlayer.rate = currentRate
        }
    }
}

import AVFoundation
import SwiftUI

/// 말하기 뒤에 한 번 트는 행동 클립. 끝나면 알려 준다.
///
/// `RemoteVideoPlayerView` 는 반복 재생이고 끝을 알려 주지 않아 쓸 수 없다. 이 자리는
/// **한 번만** 돌고 곧바로 대기 링으로 돌아가야 한다.
/// 미리 물려 두었다가 신호가 오면 트는 방식이다.
///
/// 예전에는 바꿀 시점에 뷰를 새로 만들었는데, 그때부터 8MB 를 열고 버퍼링하느라
/// 첫 프레임이 뜰 때까지 검은 화면이 남았다. 지금은 답변이 오는 즉시 물려 두고
/// (`isPlaying == false`) 첫 프레임까지 준비시킨 뒤, 교체 순간에 재생만 시작한다.
struct ActionClipPlayerView: UIViewRepresentable {
    let videoURL: URL
    /// 참이 되는 순간 재생을 시작한다. 거짓인 동안은 첫 프레임에서 멈춰 대기한다.
    var isPlaying: Bool = true
    /// 일부 구간만 튼다 — (시작 초, 길이). 말하기 클립은 15초(정+역재생)라
    /// 가운데 6초만 잘라 쓴다.
    var playRange: (start: Double, seconds: Double)? = nil
    /// 재생 배속. 1.0 이 원본 속도다.
    ///
    /// 클립이 10초라 감정 하나가 너무 길게 늘어진다. 1.2~1.5배면 동작이
    /// 또렷해지면서 대화 흐름을 안 끊는다.
    var rate: Float = 1.0
    var videoGravity: AVLayerVideoGravity = .resizeAspectFill
    /// 첫 프레임이 실제로 화면에 올라온 순간. "틀라고 시킨 때"와 "보이기 시작한 때"는
    /// 다르고, 사용자가 보는 건 뒤엣것이다.
    var onFirstFrame: (() -> Void)?
    /// 마지막 인자라 호출부가 trailing closure 로 쓴다.
    var onFinished: (() -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> ActionClipContainerView {
        let view = ActionClipContainerView(
            videoURL: videoURL, isPlaying: isPlaying, playRange: playRange,
            rate: rate, videoGravity: videoGravity
        )
        view.onFinished = { context.coordinator.onFinished?() }
        view.onFirstFrame = { context.coordinator.onFirstFrame?() }
        context.coordinator.onFinished = onFinished
        context.coordinator.onFirstFrame = onFirstFrame
        return view
    }

    func updateUIView(_ uiView: ActionClipContainerView, context: Context) {
        context.coordinator.onFinished = onFinished
        context.coordinator.onFirstFrame = onFirstFrame
        uiView.setPlaying(isPlaying)
    }

    final class Coordinator {
        var onFinished: (() -> Void)?
        var onFirstFrame: (() -> Void)?
    }
}

final class ActionClipContainerView: UIView {
    var onFinished: (() -> Void)?
    var onFirstFrame: (() -> Void)?
    /// 첫 프레임은 한 번만 알린다.
    private var announcedFirstFrame = false
    private var readyObservation: NSKeyValueObservation?

    private let player = AVPlayer()
    private let playerLayer = AVPlayerLayer()
    private var observer: NSObjectProtocol?
    /// 끝을 두 번 알리지 않는다. 알림과 감시 타이머가 겹칠 수 있다.
    private var done = false
    private var started = false

    private let playRange: (start: Double, seconds: Double)?
    private let rate: Float

    init(videoURL: URL, isPlaying: Bool,
         playRange: (start: Double, seconds: Double)? = nil,
         rate: Float = 1.0,
         videoGravity: AVLayerVideoGravity) {
        self.playRange = playRange
        self.rate = rate
        super.init(frame: .zero)
        // 투명 배경 — 영상이 뜰 때까지 밑의 idle 이 계속 보인다. 검게 가리면
        // '눌렀는데 안 나온다' 로 보인다.
        backgroundColor = .clear
        playerLayer.videoGravity = videoGravity
        playerLayer.player = player
        layer.addSublayer(playerLayer)

        let item = AVPlayerItem(url: videoURL)

        // 아이템이 준비된 순간을 본다. 레이어의 isReadyForDisplay 를 보면 안 된다 —
        // 물려만 둔 동안 이 뷰는 opacity 0 이라 iOS 가 레이어를 그리지 않고,
        // 그리지 않으면 그 값은 영영 true 가 되지 않는다. 실제로 그것 때문에
        // "첫 프레임 준비됨" 신호가 한 번도 오지 않아, 클립이 예전처럼 말이
        // 끝나기를 기다렸다(자막 뜨고 몇 초 멈춘 것처럼 보이던 것이 이것이다).
        readyObservation = item.observe(\.status, options: [.initial, .new]) {
            [weak self] item, _ in
            guard let self, item.status == .readyToPlay, !self.announcedFirstFrame else { return }
            self.announcedFirstFrame = true
            DispatchQueue.main.async { self.onFirstFrame?() }
        }
        observer = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main
        ) { [weak self] _ in self?.finish() }

        // 소리는 WebRTC 로 따로 온다. 클립의 오디오 트랙이 겹쳐 들리면 안 된다.
        player.isMuted = true
        // 첫 프레임이 준비되는 즉시 시작한다. 버퍼를 채우느라 미루지 않는다.
        player.automaticallyWaitsToMinimizeStalling = false
        player.replaceCurrentItem(with: item)
        // 구간 재생이면 시작점으로 미리 가 둔다 — 미리보기 프레임도 그 지점이 된다.
        if let r = playRange {
            player.seek(to: CMTime(seconds: r.start, preferredTimescale: 600),
                        toleranceBefore: .zero, toleranceAfter: .zero)
        }
        // 첫 프레임까지 미리 그려 둔다. 이래야 보여 주는 순간 검지 않다.
        player.pause()
        setPlaying(isPlaying)
    }

    /// 재생 시작 신호. 한 번 시작하면 되돌리지 않는다.
    func setPlaying(_ on: Bool) {
        guard on, !started else { return }
        started = true
        // rate 를 넣으면 그 속도로 재생이 시작된다(play() 는 항상 1.0 이다).
        player.rate = rate
        if let r = playRange {
            // 구간이 끝나면 거기서 끝낸다. 파일 끝 알림은 안 온다.
            // 배속하면 그만큼 빨리 지나가므로 실제 걸리는 시간으로 잰다.
            let wall = r.seconds / Double(max(rate, 0.1))
            DispatchQueue.main.asyncAfter(deadline: .now() + wall) { [weak self] in self?.finish() }
        }
        // 끝 알림이 안 오는 경우(디코딩 실패·빈 자산)에도 대기 화면으로는 돌아가야 한다.
        // 말하기 클립이 15초 통짜라 그보다 넉넉해야 한다.
        DispatchQueue.main.asyncAfter(deadline: .now() + 17) { [weak self] in self?.finish() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        playerLayer.frame = bounds
    }

    private func finish() {
        guard !done else { return }
        done = true
        onFinished?()
    }
}

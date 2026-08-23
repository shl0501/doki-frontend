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
    /// 일부 구간만 튼다 — (시작 초, 길이). 말하기 클립은 12초(정+역재생)라
    /// 가운데 6초만 잘라 쓴다.
    var playRange: (start: Double, seconds: Double)? = nil
    var videoGravity: AVLayerVideoGravity = .resizeAspectFill
    var onFinished: (() -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> ActionClipContainerView {
        let view = ActionClipContainerView(
            videoURL: videoURL, isPlaying: isPlaying, playRange: playRange,
            videoGravity: videoGravity
        )
        view.onFinished = { context.coordinator.onFinished?() }
        context.coordinator.onFinished = onFinished
        return view
    }

    func updateUIView(_ uiView: ActionClipContainerView, context: Context) {
        context.coordinator.onFinished = onFinished
        uiView.setPlaying(isPlaying)
    }

    final class Coordinator {
        var onFinished: (() -> Void)?
    }
}

final class ActionClipContainerView: UIView {
    var onFinished: (() -> Void)?

    private let player = AVPlayer()
    private let playerLayer = AVPlayerLayer()
    private var observer: NSObjectProtocol?
    /// 끝을 두 번 알리지 않는다. 알림과 감시 타이머가 겹칠 수 있다.
    private var done = false
    private var started = false

    private let playRange: (start: Double, seconds: Double)?

    init(videoURL: URL, isPlaying: Bool,
         playRange: (start: Double, seconds: Double)? = nil,
         videoGravity: AVLayerVideoGravity) {
        self.playRange = playRange
        super.init(frame: .zero)
        backgroundColor = .black
        playerLayer.videoGravity = videoGravity
        playerLayer.player = player
        layer.addSublayer(playerLayer)

        let item = AVPlayerItem(url: videoURL)
        observer = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main
        ) { [weak self] _ in self?.finish() }

        // 소리는 WebRTC 로 따로 온다. 클립의 오디오 트랙이 겹쳐 들리면 안 된다.
        player.isMuted = true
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
        player.play()
        if let r = playRange {
            // 구간이 끝나면 거기서 끝낸다. 파일 끝 알림은 안 온다.
            DispatchQueue.main.asyncAfter(deadline: .now() + r.seconds) { [weak self] in self?.finish() }
        }
        // 끝 알림이 안 오는 경우(디코딩 실패·빈 자산)에도 대기 링으로는 돌아가야 한다.
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in self?.finish() }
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

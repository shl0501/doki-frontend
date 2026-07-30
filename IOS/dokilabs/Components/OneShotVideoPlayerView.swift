import AVKit
import SwiftUI

/// 번들 영상을 한 번만 재생하고 끝나면 알려 준다.
/// 결과 영상처럼 '다 보고 나서 다음이 있는' 연출에 쓴다.
struct OneShotVideoPlayerView: UIViewRepresentable {
    let resourceName: String
    var fileExtension: String = "mp4"
    var isMuted: Bool = false
    var videoGravity: AVLayerVideoGravity = .resizeAspectFill
    var onFinished: (() -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> OneShotPlayerContainerView {
        let view = OneShotPlayerContainerView(
            resourceName: resourceName,
            fileExtension: fileExtension,
            isMuted: isMuted,
            videoGravity: videoGravity
        )
        view.onFinished = { context.coordinator.onFinished?() }
        return view
    }

    func updateUIView(_ uiView: OneShotPlayerContainerView, context: Context) {
        context.coordinator.onFinished = onFinished
        uiView.setMuted(isMuted)
    }

    final class Coordinator {
        var onFinished: (() -> Void)?
    }
}

final class OneShotPlayerContainerView: UIView {
    private let player = AVPlayer()
    private let playerLayer = AVPlayerLayer()
    private var endObserver: NSObjectProtocol?
    private var started = false
    var onFinished: (() -> Void)?

    init(
        resourceName: String,
        fileExtension: String,
        isMuted: Bool,
        videoGravity: AVLayerVideoGravity
    ) {
        super.init(frame: .zero)
        backgroundColor = .black
        playerLayer.videoGravity = videoGravity
        playerLayer.player = player
        layer.addSublayer(playerLayer)

        player.isMuted = isMuted
        if let url = Bundle.main.url(forResource: resourceName, withExtension: fileExtension) {
            player.replaceCurrentItem(with: AVPlayerItem(url: url))
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self,
                  let item = notification.object as? AVPlayerItem,
                  item === self.player.currentItem else { return }
            self.onFinished?()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        playerLayer.frame = bounds
        // 파일이 없으면 currentItem이 nil이라 재생을 시도하지 않는다.
        if !started, player.currentItem != nil, bounds.width > 0 {
            started = true
            player.play()
        }
    }

    func setMuted(_ isMuted: Bool) { player.isMuted = isMuted }
}
